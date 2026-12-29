#!/bin/sh
#: Name:        GenerateSnapshot.sh
#: Purpose:     Generates provider-scoped golden snapshots: wintersys-adt-<provider>-<role>-<os>-<arch>.qcow2
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     2.8
set -e
umask 022

if [ -r /home/buildhome.dat ]; then
	BUILD_HOME="$("${CAT:-cat}" /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"
else
	BUILD_HOME="/root"
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DRIVER_DIR="${DRIVER_DIR:-${SCRIPT_DIR}/drivers}"
GET_VAR_SCRIPT="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
GET_PRIV_IP_SCRIPT="${BUILD_HOME}/services/server/GetServerPrivateIPAddresses.sh"

PROVIDER=""; MACHINE_NAME=""; ROLE_SLUG=""; BUILD_ID=""; REGION=""; OUT_QCOW2=""; SKIP_GENERALISE=0
WORK_DIR="/var/tmp/generate-snapshot-$$"

die() { "${PRINTF:-printf}" "ERROR: %s\n" "$*" >&2; exit 1; }
log() { "${PRINTF:-printf}" "\n==> %s\n" "$*"; }
cleanup() { [ -n "${WORK_DIR:-}" ] && [ -d "${WORK_DIR}" ] && "${RM:-rm}" -rf "${WORK_DIR}"; }

prompt_secret() {
	VAR_NAME="$1"; PROMPT_TEXT="$2"
	eval "CUR_VAL=\${${VAR_NAME}:-}"
	[ -n "${CUR_VAL}" ] && return 0
	[ -t 0 ] || [ -r /dev/tty ] || die "Required credential ${VAR_NAME} is not set"
	"${PRINTF:-printf}" "%s: " "${PROMPT_TEXT}" >/dev/tty
	stty -echo </dev/tty 2>/dev/null || true; read -r INPUT_VAL </dev/tty; stty echo </dev/tty 2>/dev/null || true
	"${PRINTF:-printf}" "\n" >/dev/tty
	[ -n "${INPUT_VAL}" ] || die "Empty value for ${VAR_NAME}"
	export "${VAR_NAME}=${INPUT_VAL}"
}

detect_role_from_name() {
	case "$1" in
		ws-*)   "${PRINTF:-printf}" 'webserver' ;;
		db-*)   "${PRINTF:-printf}" 'database' ;;
		rp-*)   "${PRINTF:-printf}" 'reverseproxy' ;;
		auth-*) "${PRINTF:-printf}" 'authenticator' ;;
		as-*)   "${PRINTF:-printf}" 'autoscaler' ;;
		*)      "${PRINTF:-printf}" 'server' ;;
	esac
}

while [ "$#" -gt 0 ]; do
	case "$1" in
		--provider)        PROVIDER="$2"; shift 2 ;;
		--name)            MACHINE_NAME="$2"; shift 2 ;;
		--role)            ROLE_SLUG="$2"; shift 2 ;;
		--build-id)        BUILD_ID="$2"; shift 2 ;;
		--region)          REGION="$2"; shift 2 ;;
		--out)             OUT_QCOW2="$2"; shift 2 ;;
		--skip-generalise) SKIP_GENERALISE=1; shift 1 ;;
		*)                 die "Unknown argument: $1" ;;
	esac
done

[ -n "${PROVIDER}" ] && [ -n "${MACHINE_NAME}" ] || die "--provider and --name are required"
[ -n "${ROLE_SLUG}" ] || ROLE_SLUG="$(detect_role_from_name "${MACHINE_NAME}")"
[ -n "${BUILD_ID}" ] || [ ! -r "${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER" ] || BUILD_ID="$("${CAT:-cat}" "${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER")"
[ -n "${REGION}" ] || { [ -x "${GET_VAR_SCRIPT}" ] && REGION="$("${GET_VAR_SCRIPT}" REGION 2>/dev/null || true)"; }
[ -n "${REGION}" ] || REGION="gb-lon"

RUNTIME_DIR="${BUILD_HOME}/runtime/${PROVIDER}/${BUILD_ID}"
if [ -r "${RUNTIME_DIR}/TOKEN" ]; then
	SAVED_TOKEN="$("${CAT:-cat}" "${RUNTIME_DIR}/TOKEN")"
	case "${PROVIDER}" in
		linode)       [ -z "${LINODE_TOKEN:-}" ]              && export LINODE_TOKEN="${SAVED_TOKEN}" ;;
		digitalocean) [ -z "${DIGITALOCEAN_ACCESS_TOKEN:-}" ] && export DIGITALOCEAN_ACCESS_TOKEN="${SAVED_TOKEN}" ;;
		vultr)        [ -z "${VULTR_API_KEY:-}" ]             && export VULTR_API_KEY="${SAVED_TOKEN}" ;;
	esac
fi

SSH_PORT="22"; ALGORITHM="rsa"
[ -x "${GET_VAR_SCRIPT}" ] && SSH_PORT="$("${GET_VAR_SCRIPT}" SSH_PORT 2>/dev/null || "${PRINTF:-printf}" '22')"
[ -x "${GET_VAR_SCRIPT}" ] && ALGORITHM="$("${GET_VAR_SCRIPT}" ALGORITHM 2>/dev/null || "${PRINTF:-printf}" 'rsa')"
ADT_SSH_KEY="${RUNTIME_DIR}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_ID}"
[ -r "${ADT_SSH_KEY}" ] || die "Build SSH key not found at ${ADT_SSH_KEY}"
SERVER_USERNAME="$("${CAT:-cat}" "${RUNTIME_DIR}/credentials/SERVERUSER")"
SERVER_USER_PASSWORD="$("${CAT:-cat}" "${RUNTIME_DIR}/credentials/SERVERUSERPASSWORD")"

DRIVER_FILE="${DRIVER_DIR}/${PROVIDER}.sh"
[ -r "${DRIVER_FILE}" ] || die "Provider driver not found: ${DRIVER_FILE}"
. "${DRIVER_FILE}"
driver_check_dependencies

adt_ssh_exec() {
	"${SSH:-ssh}" -o ConnectTimeout=10 -o ConnectionAttempts=2 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
		-p "${SSH_PORT}" -i "${ADT_SSH_KEY}" "${SERVER_USERNAME}@$1" "$2"
}

trap cleanup EXIT
trap 'exit 1' HUP INT TERM

INST_ID=""; INST_IP=""
driver_resolve_instance "${MACHINE_NAME}"
[ -n "${INST_ID}" ] && [ -n "${INST_IP}" ] || die "Could not resolve instance '${MACHINE_NAME}' on ${PROVIDER}"

SSH_TARGET_IP="${INST_IP}"
if [ -f "${RUNTIME_DIR}/VPC-ACTIVE" ] && [ -x "${GET_PRIV_IP_SCRIPT}" ]; then
	export CLOUDHOST="${PROVIDER}" BUILD_IDENTIFIER="${BUILD_ID}"
	FIRST_PRIV="$("${GET_PRIV_IP_SCRIPT}" "${MACHINE_NAME}" 2>/dev/null | "${AWK:-awk}" '{print $1}' || true)"
	[ -n "${FIRST_PRIV}" ] && SSH_TARGET_IP="${FIRST_PRIV}"
fi

"${MKDIR:-mkdir}" -p "${WORK_DIR}"
TMP_MANIFEST="${WORK_DIR}/probe.manifest"
MANIFEST_CMD="OS_PRETTY='unknown'; OS_ID='linux'; OS_VER=''; \
if [ -r /etc/os-release ]; then \
  OS_PRETTY=\$(awk -F= '/^PRETTY_NAME=/ {gsub(/\"/, \"\", \$2); print \$2; exit}' /etc/os-release); \
  OS_ID=\$(awk -F= '/^ID=/ {gsub(/\"/, \"\", \$2); print tolower(\$2); exit}' /etc/os-release); \
  OS_VER=\$(awk -F= '/^VERSION_ID=/ {gsub(/[\"\\.]/, \"\", \$2); print \$2; exit}' /etc/os-release); \
fi; \
RAW_ARCH=\$(uname -m); case \"\${RAW_ARCH}\" in x86_64) ARCH_SLUG='amd64' ;; aarch64|arm64) ARCH_SLUG='arm64' ;; *) ARCH_SLUG=\"\${RAW_ARCH}\" ;; esac; \
WEBSERVER='none'; WEBSERVER_VER='none'; \
if command -v nginx >/dev/null 2>&1; then WEBSERVER='nginx'; WEBSERVER_VER=\$(nginx -v 2>&1 | awk -F/ '{print \$2}' | head -n 1); \
elif command -v apache2 >/dev/null 2>&1; then WEBSERVER='apache2'; WEBSERVER_VER=\$(apache2 -v 2>/dev/null | awk -F'[ /]' '/Server version/ {print \$4; exit}'); fi; \
PHP_VER='none'; command -v php >/dev/null 2>&1 && PHP_VER=\$(php -r 'echo PHP_VERSION;' 2>/dev/null || php -v | awk 'NR==1 {print \$2}'); \
DATABASE='none'; DATABASE_VER='none'; \
if command -v mariadb >/dev/null 2>&1; then DATABASE='mariadb'; DATABASE_VER=\$(mariadb --version 2>/dev/null | awk '{for(i=1;i<=NF;i++) if(\$i ~ /^[0-9]+\\.[0-9]+/) {gsub(/,.*/, \"\", \$i); print \$i; exit}}'); \
elif command -v postgres >/dev/null 2>&1; then DATABASE='postgresql'; DATABASE_VER=\$(postgres --version 2>/dev/null | awk '{print \$3; exit}'); fi; \
printf 'OS_SLUG=%s%s\nARCH_SLUG=%s\nCAPTURED_UTC=%s\nOS=%s\nKERNEL=%s\nARCH=%s\nWEBSERVER=%s\nWEBSERVER_VERSION=%s\nPHP_VERSION=%s\nDATABASE=%s\nDATABASE_VERSION=%s\n' \
\"\${OS_ID}\" \"\${OS_VER}\" \"\${ARCH_SLUG}\" \"\$(date -u +%Y-%m-%dT%H:%M:%SZ)\" \"\${OS_PRETTY}\" \"\$(uname -r)\" \"\${RAW_ARCH}\" \"\${WEBSERVER}\" \"\${WEBSERVER_VER}\" \"\${PHP_VER}\" \"\${DATABASE}\" \"\${DATABASE_VER}\""

adt_ssh_exec "${SSH_TARGET_IP}" "${MANIFEST_CMD}" > "${TMP_MANIFEST}" || die "Failed to probe ${SSH_TARGET_IP}"

OS_SLUG="$("${AWK:-awk}" -F= '/^OS_SLUG=/ {print $2; exit}' "${TMP_MANIFEST}")"
ARCH_SLUG="$("${AWK:-awk}" -F= '/^ARCH_SLUG=/ {print $2; exit}' "${TMP_MANIFEST}")"
[ -z "${OUT_QCOW2}" ] && OUT_QCOW2="/var/tmp/wintersys-snapshots/wintersys-adt-${PROVIDER}-${ROLE_SLUG}-${OS_SLUG}-${ARCH_SLUG}.qcow2"

"${MKDIR:-mkdir}" -p "$(dirname "${OUT_QCOW2}")"
MANIFEST_FILE="${OUT_QCOW2%.qcow2}.manifest"
SNAP_BASE="$(basename "${OUT_QCOW2%.qcow2}")"
{
	"${PRINTF:-printf}" "# Wintersys ADT Golden Snapshot Software Manifest\nSNAPSHOT_NAME=%s\nCLOUDHOST=%s\nROLE=%s\n" "${SNAP_BASE}" "${PROVIDER}" "${ROLE_SLUG}"
	"${GREP:-grep}" -Ev '^(OS_SLUG|ARCH_SLUG)=' "${TMP_MANIFEST}"
} > "${MANIFEST_FILE}"

if ! command -v hotswap_export_qcow2 >/dev/null 2>&1 && [ "${SKIP_GENERALISE}" -eq 0 ]; then
	adt_ssh_exec "${SSH_TARGET_IP}" "DEBIAN_FRONTEND=noninteractive ${PRINTF:-printf} '%s\n' '${SERVER_USER_PASSWORD}' | sudo -S sh -c 'cd / && TARGET_HOME=\$(cat /home/homedir.dat) && \"\${TARGET_HOME}/utilities/snapshots/GeneraliseADTServer.sh\" --yes'"
fi

log "Exporting ${SNAP_BASE} -> ${OUT_QCOW2}"
driver_export_qcow2 "${INST_ID}" "${INST_IP}" "${OUT_QCOW2}"

[ -s "${OUT_QCOW2}" ] || die "Snapshot file missing or empty: ${OUT_QCOW2}"
qemu-img check "${OUT_QCOW2}" >/dev/null || die "qemu-img check failed on ${OUT_QCOW2}"
sha256sum "${OUT_QCOW2}" > "${OUT_QCOW2}.sha256"

log "Snapshot complete:"
"${PRINTF:-printf}" "  Image:    %s\n  Checksum: %s\n  Manifest: %s\n" "${OUT_QCOW2}" "${OUT_QCOW2}.sha256" "${MANIFEST_FILE}"
