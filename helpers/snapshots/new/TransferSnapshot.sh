#!/bin/sh
#: Name:        TransferSnapshot.sh
#: Purpose:     Provider-agnostic golden image exporter & importer across Linode, Exoscale, DigitalOcean & Vultr
#: Author:      Peter Winter
#: Date:        27/12/2026
#: Version:     1.1
#:
#: Usage:       TransferSnapshot.sh [--source PROVIDER --instance-id ID | --from-datastore] --target PROVIDER --name NAME [OPTIONS]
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
DATASTORE_BUCKET="${DATASTORE_BUCKET:-}"
DATASTORE_ENDPOINT="${DATASTORE_ENDPOINT:-}"
FROM_DATASTORE=0
PRINT_IMAGE_ID=0
SKIP_GENERALISE=0
WORK_DIR="/var/tmp/snapshot-xfer-$$"

die() { "${PRINTF:-printf}" "ERROR: %s\n" "$*" >&2; exit 1; }
log() {
	if [ "${PRINT_IMAGE_ID}" -eq 1 ]; then
		"${PRINTF:-printf}" "\n==> %s\n" "$*" >&2
	else
		"${PRINTF:-printf}" "\n==> %s\n" "$*"
	fi
}
cleanup() { [ -n "${WORK_DIR:-}" ] && [ -d "${WORK_DIR}" ] && "${RM:-rm}" -rf "${WORK_DIR}"; }

while [ "$#" -gt 0 ]; do
	case "$1" in
		--source)             [ "$#" -ge 2 ] || die "Missing source"; SRC_PROVIDER="$2"; shift 2 ;;
		--target)             [ "$#" -ge 2 ] || die "Missing target"; DST_PROVIDER="$2"; shift 2 ;;
		--instance-id)        [ "$#" -ge 2 ] || die "Missing instance-id"; INSTANCE_ID="$2"; shift 2 ;;
		--instance-ip)        [ "$#" -ge 2 ] || die "Missing instance-ip"; INSTANCE_IP="$2"; shift 2 ;;
		--name)               [ "$#" -ge 2 ] || die "Missing name"; SNAPSHOT_NAME="$2"; shift 2 ;;
		--region)             [ "$#" -ge 2 ] || die "Missing region"; DST_REGION="$2"; shift 2 ;;
		--bucket)             [ "$#" -ge 2 ] || die "Missing bucket"; STAGE_BUCKET="$2"; shift 2 ;;
		--datastore-bucket)   [ "$#" -ge 2 ] || die "Missing datastore-bucket"; DATASTORE_BUCKET="$2"; shift 2 ;;
		--datastore-endpoint) [ "$#" -ge 2 ] || die "Missing datastore-endpoint"; DATASTORE_ENDPOINT="$2"; shift 2 ;;
		--from-datastore)     FROM_DATASTORE=1; shift 1 ;;
		--print-image-id)     PRINT_IMAGE_ID=1; shift 1 ;;
		--skip-generalise)    SKIP_GENERALISE=1; shift 1 ;;
		*)                    die "Unknown argument: $1" ;;
	esac
done

[ -n "${DST_PROVIDER}" ] && [ -n "${SNAPSHOT_NAME}" ] || die "--target and --name are required"
if [ "${FROM_DATASTORE}" -eq 0 ]; then
	[ -n "${SRC_PROVIDER}" ] && [ -n "${INSTANCE_ID}" ] || die "--source and --instance-id are required unless --from-datastore is set"
	case "${SRC_PROVIDER}" in linode|exoscale|digitalocean|vultr) ;; *) die "Unsupported source provider: ${SRC_PROVIDER}" ;; esac
	[ -r "${DRIVER_DIR}/${SRC_PROVIDER}.sh" ] || die "Missing source driver: ${DRIVER_DIR}/${SRC_PROVIDER}.sh"
fi

case "${DST_PROVIDER}" in linode|exoscale|digitalocean|vultr) ;; *) die "Unsupported target provider: ${DST_PROVIDER}" ;; esac
[ -r "${DRIVER_DIR}/${DST_PROVIDER}.sh" ] || die "Missing target driver: ${DRIVER_DIR}/${DST_PROVIDER}.sh"

for CMD in curl jq qemu-img sha256sum gzip; do
	command -v "${CMD}" >/dev/null 2>&1 || die "Missing core dependency: ${CMD}"
done

trap cleanup EXIT
trap 'exit 1' HUP INT TERM
"${MKDIR:-mkdir}" -p "${WORK_DIR}" && "${CHMOD:-chmod}" 700 "${WORK_DIR}"

QCOW_PATH="${WORK_DIR}/${SNAPSHOT_NAME}.qcow2"

if [ "${FROM_DATASTORE}" -eq 1 ]; then
	[ -n "${DATASTORE_BUCKET}" ] || die "--datastore-bucket (or DATASTORE_BUCKET env var) is required with --from-datastore"
	log "Downloading ${SNAPSHOT_NAME}.qcow2 from datastore bucket '${DATASTORE_BUCKET}'"
	if command -v s3cmd >/dev/null 2>&1 && [ -z "${DATASTORE_ENDPOINT}" ]; then
		s3cmd get --force "s3://${DATASTORE_BUCKET}/${SNAPSHOT_NAME}.qcow2" "${QCOW_PATH}" >&2 \
			|| die "Failed to fetch s3://${DATASTORE_BUCKET}/${SNAPSHOT_NAME}.qcow2 via s3cmd"
	elif command -v aws >/dev/null 2>&1; then
		if [ -n "${DATASTORE_ENDPOINT}" ]; then
			aws --endpoint-url "${DATASTORE_ENDPOINT}" s3 cp "s3://${DATASTORE_BUCKET}/${SNAPSHOT_NAME}.qcow2" "${QCOW_PATH}" >&2 \
				|| die "Failed to fetch s3://${DATASTORE_BUCKET}/${SNAPSHOT_NAME}.qcow2 via aws s3"
		else
			aws s3 cp "s3://${DATASTORE_BUCKET}/${SNAPSHOT_NAME}.qcow2" "${QCOW_PATH}" >&2 \
				|| die "Failed to fetch s3://${DATASTORE_BUCKET}/${SNAPSHOT_NAME}.qcow2 via aws s3"
		fi
	else
		die "Neither s3cmd nor aws CLI is available to fetch from datastore"
	fi
else
	if [ "${SKIP_GENERALISE}" -eq 0 ] && [ -n "${INSTANCE_IP}" ]; then
		log "Generalising source VM (${INSTANCE_IP}) before snapshot export"
		ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
			"root@${INSTANCE_IP}" "${HOME}/utilities/processing/GeneraliseSnapshot.sh --yes --poweroff" >&2 \
			|| die "Failed to generalise ${INSTANCE_IP}"
		sleep 10
	fi

	log "Exporting canonical QCOW2 from ${SRC_PROVIDER} (instance: ${INSTANCE_ID})"
	(
		. "${DRIVER_DIR}/${SRC_PROVIDER}.sh"
		driver_check_dependencies
		driver_export_qcow2 "${INSTANCE_ID}" "${QCOW_PATH}" >&2
	)
fi

[ -s "${QCOW_PATH}" ] || die "Canonical QCOW2 missing or empty: ${QCOW_PATH}"
QCOW_SHA256="$(sha256sum "${QCOW_PATH}" | "${AWK:-awk}" '{print $1}')"
log "Canonical QCOW2 ready (SHA-256: ${QCOW_SHA256})"

log "Importing '${SNAPSHOT_NAME}' onto ${DST_PROVIDER}"
REGISTERED_ID="$(
	. "${DRIVER_DIR}/${DST_PROVIDER}.sh"
	driver_check_dependencies
	driver_import_qcow2 "${QCOW_PATH}" "${QCOW_SHA256}" "${SNAPSHOT_NAME}" "${DST_REGION}" "${STAGE_BUCKET}"
)"

[ -n "${REGISTERED_ID}" ] || die "Target driver ${DST_PROVIDER} did not return a registered Image ID"

if [ "${PRINT_IMAGE_ID}" -eq 1 ]; then
	"${PRINTF:-printf}" '%s\n' "${REGISTERED_ID}"
else
	log "Snapshot ready on ${DST_PROVIDER} -> Image ID: ${REGISTERED_ID}"
fi

