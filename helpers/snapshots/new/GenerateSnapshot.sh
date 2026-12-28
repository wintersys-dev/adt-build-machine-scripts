#!/bin/sh
#: Name:        GenerateSnapshot.sh
#: Purpose:     Pluggable golden snapshot orchestrator across Linode, Exoscale, DigitalOcean & Vultr
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     2.0
#:
#: Usage:       GenerateSnapshot.sh --provider PROVIDER --name MACHINE_NAME [--region REGION] [--out PATH] [--skip-generalise]
set -eu
umask 022

if [ -r /home/homedir.dat ]; then
	HOME="$("${CAT:-cat}" /home/homedir.dat)"
	[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"
elif [ -r /home/buildhome.dat ]; then
	HOME="$("${CAT:-cat}" /home/buildhome.dat)"
	[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"
else
	HOME="/root"
fi

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DRIVER_DIR="${DRIVER_DIR:-${SCRIPT_DIR}/drivers}"

PROVIDER=""
MACHINE_NAME=""
REGION="ch-gva-2"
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

validate_arguments() {
	while [ "$#" -gt 0 ]; do
		case "$1" in
			--provider)        [ "$#" -ge 2 ] || die "Missing provider"; PROVIDER="$2"; shift 2 ;;
			--name)            [ "$#" -ge 2 ] || die "Missing name"; MACHINE_NAME="$2"; shift 2 ;;
			--region)          [ "$#" -ge 2 ] || die "Missing region"; REGION="$2"; shift 2 ;;
			--out)             [ "$#" -ge 2 ] || die "Missing out"; OUT_QCOW2="$2"; shift 2 ;;
			--skip-generalise) SKIP_GENERALISE=1; shift 1 ;;
			*)                 die "Unknown argument: $1" ;;
		esac
	done

	[ -n "${PROVIDER}" ] && [ -n "${MACHINE_NAME}" ] || die "--provider and --name are required"
	case "${PROVIDER}" in *[!a-zA-Z0-9_-]*|"") die "Invalid provider: ${PROVIDER}" ;; esac
	[ -n "${OUT_QCOW2}" ] || OUT_QCOW2="/var/tmp/${MACHINE_NAME}.qcow2"
}

check_environment() {
	for CMD in curl jq openssl ssh ssh-keyscan qemu-img sha256sum; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing core dependency: ${CMD}"
	done

	DRIVER_FILE="${DRIVER_DIR}/${PROVIDER}.sh"
	[ -r "${DRIVER_FILE}" ] || die "Provider driver not found: ${DRIVER_FILE}"
	. "${DRIVER_FILE}"

	driver_check_dependencies
}

generalise_remote_vm() {
	[ "${SKIP_GENERALISE}" -eq 1 ] && return 0
	log "Generalising '${MACHINE_NAME}' (${INST_IP}) via GeneraliseADTServer.sh"
	ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes "root@${INST_IP}" \
		'cd / && HOME="$(cat /home/homedir.dat)" && "${HOME}/utilities/processing/GeneraliseADTServer.sh" --yes --poweroff' \
		|| die "Remote generalisation failed on ${INST_IP}"
	sleep 10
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
log "Resolved ${MACHINE_NAME}: ID=${INST_ID}, IP=${INST_IP}"

generalise_remote_vm

log "Exporting compressed QCOW2 snapshot -> ${OUT_QCOW2}"
driver_export_qcow2 "${INST_ID}" "${INST_IP}" "${OUT_QCOW2}"

[ -s "${OUT_QCOW2}" ] || die "Snapshot file missing or empty: ${OUT_QCOW2}"
sha256sum "${OUT_QCOW2}" > "${OUT_QCOW2}.sha256"
log "Snapshot complete: ${OUT_QCOW2} (SHA-256 saved to ${OUT_QCOW2}.sha256)"
