#!/bin/sh
#: Name:        TransferSnapshot.sh
#: Purpose:     Provider-agnostic golden image exporter & importer across Linode, Exoscale, DigitalOcean & Vultr
#: Author:      Peter Winter
#: Date:        27/12/2026
#: Version:     1.0
#:
#: Usage:       TransferSnapshot.sh --source PROVIDER --instance-id ID --target PROVIDER --name NAME [OPTIONS]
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

SRC_PROVIDER=""
DST_PROVIDER=""
INSTANCE_ID=""
INSTANCE_IP=""
SNAPSHOT_NAME=""
DST_REGION=""
STAGE_BUCKET="${STAGE_BUCKET:-wintersys-snapshots}"
SKIP_GENERALISE=0
WORK_DIR="/var/tmp/snapshot-xfer-$$"

die() { "${PRINTF:-printf}" "ERROR: %s\n" "$*" >&2; exit 1; }
log() { "${PRINTF:-printf}" "\n==> %s\n" "$*"; }
cleanup() { [ -n "${WORK_DIR:-}" ] && [ -d "${WORK_DIR}" ] && "${RM:-rm}" -rf "${WORK_DIR}"; }

while [ "$#" -gt 0 ]; do
	case "$1" in
		--source)          [ "$#" -ge 2 ] || die "Missing source"; SRC_PROVIDER="$2"; shift 2 ;;
		--target)          [ "$#" -ge 2 ] || die "Missing target"; DST_PROVIDER="$2"; shift 2 ;;
		--instance-id)     [ "$#" -ge 2 ] || die "Missing instance-id"; INSTANCE_ID="$2"; shift 2 ;;
		--instance-ip)     [ "$#" -ge 2 ] || die "Missing instance-ip"; INSTANCE_IP="$2"; shift 2 ;;
		--name)            [ "$#" -ge 2 ] || die "Missing name"; SNAPSHOT_NAME="$2"; shift 2 ;;
		--region)          [ "$#" -ge 2 ] || die "Missing region"; DST_REGION="$2"; shift 2 ;;
		--bucket)          [ "$#" -ge 2 ] || die "Missing bucket"; STAGE_BUCKET="$2"; shift 2 ;;
		--skip-generalise) SKIP_GENERALISE=1; shift 1 ;;
		*)                 die "Unknown argument: $1" ;;
	esac
done

[ -n "${SRC_PROVIDER}" ] && [ -n "${DST_PROVIDER}" ] || die "--source and --target are required"
[ -n "${INSTANCE_ID}" ] && [ -n "${SNAPSHOT_NAME}" ] || die "--instance-id and --name are required"

for P in "${SRC_PROVIDER}" "${DST_PROVIDER}"; do
	case "${P}" in linode|exoscale|digitalocean|vultr) ;; *) die "Unsupported provider: ${P}" ;; esac
	[ -r "${DRIVER_DIR}/${P}.sh" ] || die "Missing driver: ${DRIVER_DIR}/${P}.sh"
done

for CMD in curl jq ssh qemu-img sha256sum gzip; do
	command -v "${CMD}" >/dev/null 2>&1 || die "Missing core dependency: ${CMD}"
done

trap cleanup EXIT
trap 'exit 1' HUP INT TERM
"${MKDIR:-mkdir}" -p "${WORK_DIR}" && "${CHMOD:-chmod}" 700 "${WORK_DIR}"

# 1. Generalise source VM via SSH before capture (unless --skip-generalise)
if [ "${SKIP_GENERALISE}" -eq 0 ] && [ -n "${INSTANCE_IP}" ]; then
	log "Generalising source VM (${INSTANCE_IP}) before snapshot export"
	ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
		"root@${INSTANCE_IP}" "${HOME}/utilities/processing/GeneraliseSnapshot.sh --yes --poweroff" \
		|| die "Failed to generalise ${INSTANCE_IP}"
	sleep 10
fi

# 2. Export canonical QCOW2 via Source Driver
QCOW_PATH="${WORK_DIR}/${SNAPSHOT_NAME}.qcow2"
log "Exporting canonical QCOW2 from ${SRC_PROVIDER} (instance: ${INSTANCE_ID})"
(
	. "${DRIVER_DIR}/${SRC_PROVIDER}.sh"
	driver_check_dependencies
	driver_export_qcow2 "${INSTANCE_ID}" "${QCOW_PATH}"
)
[ -s "${QCOW_PATH}" ] || die "Exported QCOW2 missing or empty: ${QCOW_PATH}"
QCOW_SHA256="$(sha256sum "${QCOW_PATH}" | "${AWK:-awk}" '{print $1}')"
log "Canonical QCOW2 ready (SHA-256: ${QCOW_SHA256})"

# 3. Import/Register onto Target Provider via Target Driver
log "Importing '${SNAPSHOT_NAME}' onto ${DST_PROVIDER}"
(
	. "${DRIVER_DIR}/${DST_PROVIDER}.sh"
	driver_check_dependencies
	driver_import_qcow2 "${QCOW_PATH}" "${QCOW_SHA256}" "${SNAPSHOT_NAME}" "${DST_REGION}" "${STAGE_BUCKET}"
)

log "Snapshot transfer complete: ${SRC_PROVIDER} (${INSTANCE_ID}) -> ${DST_PROVIDER} ('${SNAPSHOT_NAME}')"
