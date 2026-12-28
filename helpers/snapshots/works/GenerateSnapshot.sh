#!/bin/sh
#: Name:        GenerateSnapshot.sh
#: Purpose:     Pluggable golden snapshot orchestrator across Linode, Exoscale, DigitalOcean & Vultr.
#:              Auto-generates meaningful release names (wintersys-adt-<role>-<os>-<arch>.qcow2),
#:              captures a software manifest, generalises the target VM, and exports .qcow2 + .sha256.
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     2.7
#:
#: Usage:       GenerateSnapshot.sh --provider PROVIDER --name MACHINE_NAME [--role ROLE] [--build-id ID] [--region REGION] [--out PATH] [--skip-generalise]
set -e
umask 022

if [ -r /home/buildhome.dat ]; then
	BUILD_HOME="$("${CAT:-cat}" /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"
elif [ -r /home/homedir.dat ]; then
	BUILD_HOME="$("${CAT:-cat}" /home/homedir.dat)"
	[ -r "${BUILD_HOME}/utilities/config/Environment.sh" ] && . "${BUILD_HOME}/utilities/config/Environment.sh"
else
	BUILD_HOME="/root"
fi

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DRIVER_DIR="${DRIVER_DIR:-${SCRIPT_DIR}/drivers}"
GET_VAR_SCRIPT="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
GET_PRIV_IP_SCRIPT="${BUILD_HOME}/services/server/GetServerPrivateIPAddresses.sh"

PROVIDER=""
MACHINE_NAME=""
ROLE_SLUG=""
BUILD_ID=""
REGION=""
OUT_QCOW2=""
SKIP_GENERALISE=0
WORK_DIR="/var/tmp/generate-snapshot-$$"

die() { "${PRINTF:-printf}" "ERROR: %s\n" "$*" >&2; exit 1; }
log() { "${PRINTF:-printf}" "\n==> %s\n" "$*"; }
cleanup() { [ -n "${WORK_DIR:-}" ] && [ -d "${WORK_DIR}" ] && "${RM:-rm}" -rf "${WORK_DIR}"; }

prompt_secret() {
	VAR_NAME="$1"
	PROMPT_TEXT="$2"
	eval "CUR_VAL=\${${VAR_NAME}:-}"
	[ -n "${CUR_VAL}" ] && return 0
	[ -t 0 ] || [ -r /dev/tty ] || die "Required credential ${VAR_NAME} is not set"

	"${PRINTF:-printf}" "%s: " "${PROMPT_TEXT}" >/dev/tty
	stty -echo </dev/tty 2>/dev/null || true
	read -r INPUT_VAL </dev/tty
	stty echo </dev/tty 2>/dev/null || true
	"${PRINTF:-printf}" "\n" >/dev/tty

	[ -n "${INPUT_VAL}" ] || die "Empty value provided for ${VAR_NAME}"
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

validate_arguments() {
	while [ "$#" -gt 0 ]; do
		case "$1" in
			--provider)        [ "$#" -ge 2 ] || die "Missing provider"; PROVIDER="$2"; shift 2 ;;
			--name)            [ "$#" -ge 2 ] || die "Missing name"; MACHINE_NAME="$2"; shift 2 ;;
			--role)            [ "$#" -ge 2 ] || die "Missing role"; ROLE_SLUG="$2"; shift 2 ;;
			--build-id)        [ "$#" -ge 2 ] || die "Missing build-id"; BUILD_ID="$2"; shift 2 ;;
			--region)          [ "$#" -ge 2 ] || die "Missing region"; REGION="$2"; shift 2 ;;
			--out)             [ "$#" -ge 2 ] || die "Missing out"; OUT_QCOW2="$2"; shift 2 ;;
			--skip-generalise) SKIP_GENERALISE=1; shift 1 ;;
			*)                 die "Unknown argument: $1" ;;
		esac
	done

	[ -n "${PROVIDER}" ] && [ -n "${MACHINE_NAME}" ] || die "--provider and --name are required"
	case "${PROVIDER}" in *[!a-zA-Z0-9_-]*|"") die "Invalid provider: ${PROVIDER}" ;; esac

	[ -n "${ROLE_SLUG}" ] || ROLE_SLUG="$(detect_role_from_name "${MACHINE_NAME}")"
	[ -n "${BUILD_ID}" ] || [ ! -r "${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER" ] || BUILD_ID="$("${CAT:-cat}" "${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER")"
	[ -n "${REGION}" ] || { [ -x "${GET_VAR_SCRIPT}" ] && REGION="$("${GET_VAR_SCRIPT}" REGION 2>/dev/null || true)"; }
	[ -n "${REGION}" ] || REGION="ch-gva-2"
}
load_build_runtime_credentials() {
	RUNTIME_DIR="${BUILD_HOME}/runtime/${PROVIDER}/${BUILD_ID}"

	if [ -r "${RUNTIME_DIR}/TOKEN" ]; then
		SAVED_TOKEN="$("${CAT:-cat}" "${RUNTIME_DIR}/TOKEN")"
		case "${PROVIDER}" in
			linode)       [ -z "${LINODE_TOKEN:-}" ]              && export LINODE_TOKEN="${SAVED_TOKEN}" ;;
			digitalocean) [ -z "${DIGITALOCEAN_ACCESS_TOKEN:-}" ] && export DIGITALOCEAN_ACCESS_TOKEN="${SAVED_TOKEN}" ;;
			vultr)        [ -z "${VULTR_API_KEY:-}" ]             && export VULTR_API_KEY="${SAVED_TOKEN}" ;;
		esac
	fi

	SSH_PORT="22"
	ALGORITHM="rsa"
	[ -x "${GET_VAR_SCRIPT}" ] && SSH_PORT="$("${GET_VAR_SCRIPT}" SSH_PORT 2>/dev/null || "${PRINTF:-printf}" '22')"
	[ -x "${GET_VAR_SCRIPT}" ] && ALGORITHM="$("${GET_VAR_SCRIPT}" ALGORITHM 2>/dev/null || "${PRINTF:-printf}" 'rsa')"

	ADT_SSH_KEY="${RUNTIME_DIR}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_ID}"
	[ -r "${ADT_SSH_KEY}" ] || die "Build SSH key not found at ${ADT_SSH_KEY} (pass --build-id)"

	SERVER_USERNAME="$("${CAT:-cat}" "${RUNTIME_DIR}/credentials/SERVERUSER")"
	SERVER_USER_PASSWORD="$("${CAT:-cat}" "${RUNTIME_DIR}/credentials/SERVERUSERPASSWORD")"
}

resolve_ssh_target_ip() {
	SSH_TARGET_IP="${INST_IP}"
	if [ -f "${RUNTIME_DIR}/VPC-ACTIVE" ] && [ -x "${GET_PRIV_IP_SCRIPT}" ]; then
		export CLOUDHOST="${PROVIDER}"
		export BUILD_IDENTIFIER="${BUILD_ID}"
		PRIV_IPS="$("${GET_PRIV_IP_SCRIPT}" "${MACHINE_NAME}" 2>/dev/null || true)"
		FIRST_PRIV="$("${PRINTF:-printf}" '%s' "${PRIV_IPS}" | "${AWK:-awk}" '{print $1}')"
		if [ -n "${FIRST_PRIV}" ] && "${PRINTF:-printf}" '%s' "${FIRST_PRIV}" | "${GREP:-grep}" -Eq '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
			SSH_TARGET_IP="${FIRST_PRIV}"
			log "VPC-ACTIVE detected: routing SSH over private VPC IP ${SSH_TARGET_IP}"
		fi
	fi
}

adt_ssh_exec() {
	TARGET_IP="$1"
	REMOTE_CMD="$2"
	"${SSH:-ssh}" -o ConnectTimeout=10 -o ConnectionAttempts=2 \
		-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
		-p "${SSH_PORT}" -i "${ADT_SSH_KEY}" \
		"${SERVER_USERNAME}@${TARGET_IP}" "${REMOTE_CMD}"
}

check_environment() {
	for CMD in curl jq openssl ssh ssh-keyscan qemu-img sha256sum; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing core dependency: ${CMD}"
	done

	load_build_runtime_credentials

	DRIVER_FILE="${DRIVER_DIR}/${PROVIDER}.sh"
	[ -r "${DRIVER_FILE}" ] || die "Provider driver not found: ${DRIVER_FILE}"
	. "${DRIVER_FILE}"

	driver_check_dependencies
}

generate_remote_manifest_and_name() {
	"${MKDIR:-mkdir}" -p "${WORK_DIR}"
	TMP_MANIFEST="${WORK_DIR}/probe.manifest"
	log "Probing OS, architecture & software stack from '${MACHINE_NAME}' (${SSH_TARGET_IP}:${SSH_PORT})"

	MANIFEST_CMD="OS_PRETTY='unknown'; OS_ID='linux'; OS_VER=''; \
if [ -r /etc/os-release ]; then \
  OS_PRETTY=\$(awk -F= '/^PRETTY_NAME=/ {gsub(/\"/, \"\", \$2); print \$2; exit}' /etc/os-release); \
  OS_ID=\$(awk -F= '/^ID=/ {gsub(/\"/, \"\", \$2); print tolower(\$2); exit}' /etc/os-release); \
  OS_VER=\$(awk -F= '/^VERSION_ID=/ {gsub(/[\"\\.]/, \"\", \$2); print \$2; exit}' /etc/os-release); \
fi; \
RAW_ARCH=\$(uname -m); \
case \"\${RAW_ARCH}\" in x86_64) ARCH_SLUG='amd64' ;; aarch64|arm64) ARCH_SLUG='arm64' ;; *) ARCH_SLUG=\"\${RAW_ARCH}\" ;; esac; \
WEBSERVER='none'; WEBSERVER_VER='none'; \
if command -v nginx >/dev/null 2>&1; then WEBSERVER='nginx'; WEBSERVER_VER=\$(nginx -v 2>&1 | awk -F/ '{print \$2}' | head -n 1); \
elif command -v apache2 >/dev/null 2>&1; then WEBSERVER='apache2'; WEBSERVER_VER=\$(apache2 -v 2>/dev/null | awk -F'[ /]' '/Server version/ {print \$4; exit}'); \
elif command -v lighttpd >/dev/null 2>&1; then WEBSERVER='lighttpd'; WEBSERVER_VER=\$(lighttpd -v 2>/dev/null | awk -F'[ /]' '{print \$2; exit}'); fi; \
PHP_VER='none'; PHP_MODULES='none'; \
if command -v php >/dev/null 2>&1; then PHP_VER=\$(php -r 'echo PHP_VERSION;' 2>/dev/null || php -v | awk 'NR==1 {print \$2}'); PHP_MODULES=\$(php -m 2>/dev/null | grep -Ev '^(\\[|$)' | tr '\\n' ',' | sed 's/,$//'); fi; \
DATABASE='none'; DATABASE_VER='none'; \
if command -v mariadb >/dev/null 2>&1; then DATABASE='mariadb'; DATABASE_VER=\$(mariadb --version 2>/dev/null | awk '{for(i=1;i<=NF;i++) if(\$i ~ /^[0-9]+\\.[0-9]+/) {gsub(/,.*/, \"\", \$i); print \$i; exit}}'); \
elif command -v mysqld >/dev/null 2>&1; then DATABASE='mysql'; DATABASE_VER=\$(mysqld --version 2>/dev/null | awk '{for(i=1;i<=NF;i++) if(\$i ~ /^[0-9]+\\.[0-9]+/) {gsub(/,.*/, \"\", \$i); print \$i; exit}}'); \
elif command -v postgres >/dev/null 2>&1; then DATABASE='postgresql'; DATABASE_VER=\$(postgres --version 2>/dev/null | awk '{print \$3; exit}'); fi; \
CLOUD_INIT_VER=\$(cloud-init --version 2>&1 | awk '{print \$NF}' | head -n 1 || printf 'none'); \
WIREGUARD_VER=\$(wg --version 2>&1 | awk '{print \$2}' | head -n 1 || printf 'none'); \
ENABLED_SERVICES=\$(systemctl list-unit-files --type=service --state=enabled --no-legend 2>/dev/null | awk '\$1 ~ /^(nginx|apache2|lighttpd|php.*-fpm|mariadb|mysql|postgresql|wg-quick@|haproxy|cloud-init)/ {print \$1}' | tr '\\n' ',' | sed 's/,$//'); \
printf 'OS_SLUG=%s%s\nARCH_SLUG=%s\nCAPTURED_UTC=%s\nOS=%s\nKERNEL=%s\nARCH=%s\nWEBSERVER=%s\nWEBSERVER_VERSION=%s\nPHP_VERSION=%s\nPHP_MODULES=%s\nDATABASE=%s\nDATABASE_VERSION=%s\nCLOUD_INIT_VERSION=%s\nWIREGUARD_VERSION=%s\nENABLED_SERVICES=%s\n' \
\"\${OS_ID}\" \"\${OS_VER}\" \"\${ARCH_SLUG}\" \"\$(date -u +%Y-%m-%dT%H:%M:%SZ)\" \"\${OS_PRETTY}\" \"\$(uname -r)\" \"\${RAW_ARCH}\" \"\${WEBSERVER}\" \"\${WEBSERVER_VER}\" \"\${PHP_VER}\" \"\${PHP_MODULES:-none}\" \"\${DATABASE}\" \"\${DATABASE_VER}\" \"\${CLOUD_INIT_VER:-none}\" \"\${WIREGUARD_VER:-none}\" \"\${ENABLED_SERVICES:-none}\""

	adt_ssh_exec "${SSH_TARGET_IP}" "${MANIFEST_CMD}" > "${TMP_MANIFEST}" \
		|| die "Failed to capture software manifest from ${SSH_TARGET_IP}"

	OS_SLUG="$("${AWK:-awk}" -F= '/^OS_SLUG=/ {print $2; exit}' "${TMP_MANIFEST}")"
	ARCH_SLUG="$("${AWK:-awk}" -F= '/^ARCH_SLUG=/ {print $2; exit}' "${TMP_MANIFEST}")"
	[ -n "${OS_SLUG}" ] || OS_SLUG="linux"
	[ -n "${ARCH_SLUG}" ] || ARCH_SLUG="amd64"

	if [ -z "${OUT_QCOW2}" ]; then
		OUT_QCOW2="/var/tmp/wintersys-snapshots/wintersys-adt-${ROLE_SLUG}-${OS_SLUG}-${ARCH_SLUG}.qcow2"
	fi

	"${MKDIR:-mkdir}" -p "$(dirname "${OUT_QCOW2}")"
	MANIFEST_FILE="${OUT_QCOW2%.qcow2}.manifest"
	SNAP_BASE="$(basename "${OUT_QCOW2%.qcow2}")"

	{
		"${PRINTF:-printf}" "# Wintersys ADT Golden Snapshot Software Manifest\n"
		"${PRINTF:-printf}" "SNAPSHOT_NAME=%s\n" "${SNAP_BASE}"
		"${PRINTF:-printf}" "ROLE=%s\n" "${ROLE_SLUG}"
		"${GREP:-grep}" -Ev '^(OS_SLUG|ARCH_SLUG)=' "${TMP_MANIFEST}"
	} > "${MANIFEST_FILE}"
	log "Resolved meaningful snapshot name: ${SNAP_BASE} -> ${OUT_QCOW2}"
}
generalise_remote_vm() {
	[ "${SKIP_GENERALISE}" -eq 1 ] && return 0
	log "Generalising '${MACHINE_NAME}' (${SSH_TARGET_IP}) via sudo GeneraliseADTServer.sh"
	adt_ssh_exec "${SSH_TARGET_IP}" \
		"DEBIAN_FRONTEND=noninteractive ${PRINTF:-printf} '%s\n' '${SERVER_USER_PASSWORD}' | sudo -S sh -c 'cd / && TARGET_HOME=\$(cat /home/homedir.dat) && \"\${TARGET_HOME}/utilities/snapshots/GeneraliseADTServer.sh\" --yes'" \
		|| die "Remote generalisation failed on ${SSH_TARGET_IP}"
	log "Remote generalisation and security audit PASSED"
}

trap cleanup EXIT
trap 'exit 1' HUP INT TERM

validate_arguments "$@"
check_environment

INST_ID=""
INST_IP=""
log "Resolving instance '${MACHINE_NAME}' via ${PROVIDER} driver"
driver_resolve_instance "${MACHINE_NAME}"
[ -n "${INST_ID}" ] && [ -n "${INST_IP}" ] || die "Could not resolve instance '${MACHINE_NAME}' on ${PROVIDER}"
log "Resolved ${MACHINE_NAME}: ID=${INST_ID}, PublicIP=${INST_IP}"

resolve_ssh_target_ip
generate_remote_manifest_and_name

if ! command -v hotswap_export_qcow2 >/dev/null 2>&1; then
	generalise_remote_vm
fi

log "Exporting zlib-compressed QCOW2 snapshot -> ${OUT_QCOW2}"
driver_export_qcow2 "${INST_ID}" "${INST_IP}" "${OUT_QCOW2}"

[ -s "${OUT_QCOW2}" ] || die "Snapshot file missing or empty: ${OUT_QCOW2}"
log "Verifying QCOW2 structural integrity & generating SHA-256"
qemu-img check "${OUT_QCOW2}" >/dev/null || die "qemu-img check failed on ${OUT_QCOW2}"
sha256sum "${OUT_QCOW2}" > "${OUT_QCOW2}.sha256"

log "Snapshot complete:"
"${PRINTF:-printf}" "  Image:    %s\n" "${OUT_QCOW2}"
"${PRINTF:-printf}" "  Checksum: %s\n" "${OUT_QCOW2}.sha256"
"${PRINTF:-printf}" "  Manifest: %s\n" "${OUT_QCOW2%.qcow2}.manifest"
