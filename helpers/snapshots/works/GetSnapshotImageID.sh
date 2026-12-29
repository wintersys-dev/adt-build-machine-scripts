#!/bin/sh
#: Name:        GetSnapshotImageID.sh
#: Purpose:     Resolves a golden snapshot name to a native Image/Template ID on Linode, Exoscale,
#:              DigitalOcean, or Vultr. Downloads, SHA-256 verifies, and registers the .qcow2
#:              automatically if it does not yet exist in the target provider/region.
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     1.0
#:
#: Usage:       GetSnapshotImageID.sh --provider PROVIDER --name SNAPSHOT_NAME --image-url URL [--region REGION] [--build-id ID]
set -e
umask 022

if [ -r /home/buildhome.dat ]; then
	BUILD_HOME="$("${CAT:-cat}" /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"
else
	BUILD_HOME="/root"
fi

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
IMPORTER_DIR="${IMPORTER_DIR:-${SCRIPT_DIR}/importers}"
GET_VAR_SCRIPT="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

PROVIDER=""
SNAPSHOT_NAME=""
IMAGE_URL=""
REGION=""
BUILD_ID=""
WORK_DIR="/var/tmp/snapshot-import-$$"

die() { "${PRINTF:-printf}" "ERROR: %s\n" "$*" >&2; exit 1; }
log() { "${PRINTF:-printf}" "==> %s\n" "$*" >&2; }
cleanup() { [ -n "${WORK_DIR:-}" ] && [ -d "${WORK_DIR}" ] && "${RM:-rm}" -rf "${WORK_DIR}"; }

while [ "$#" -gt 0 ]; do
	case "$1" in
		--provider)  [ "$#" -ge 2 ] || die "Missing provider"; PROVIDER="$2"; shift 2 ;;
		--name)      [ "$#" -ge 2 ] || die "Missing name"; SNAPSHOT_NAME="$2"; shift 2 ;;
		--image-url) [ "$#" -ge 2 ] || die "Missing image-url"; IMAGE_URL="$2"; shift 2 ;;
		--region)    [ "$#" -ge 2 ] || die "Missing region"; REGION="$2"; shift 2 ;;
		--build-id)  [ "$#" -ge 2 ] || die "Missing build-id"; BUILD_ID="$2"; shift 2 ;;
		*)           die "Unknown argument: $1" ;;
	esac
done

[ -n "${PROVIDER}" ] && [ -n "${SNAPSHOT_NAME}" ] && [ -n "${IMAGE_URL}" ] \
	|| die "--provider, --name, and --image-url are required"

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
if [ "${PROVIDER}" = "exoscale" ] && [ -x "${GET_VAR_SCRIPT}" ]; then
	[ -z "${EXOSCALE_API_KEY:-}" ]    && export EXOSCALE_API_KEY="$("${GET_VAR_SCRIPT}" ACCESS_KEY 2>/dev/null || true)"
	[ -z "${EXOSCALE_API_SECRET:-}" ] && export EXOSCALE_API_SECRET="$("${GET_VAR_SCRIPT}" SECRET_KEY 2>/dev/null || true)"
fi

IMPORTER_FILE="${IMPORTER_DIR}/${PROVIDER}.sh"
[ -r "${IMPORTER_FILE}" ] || die "Importer not found: ${IMPORTER_FILE}"
. "${IMPORTER_FILE}"

trap cleanup EXIT
trap 'exit 1' HUP INT TERM

EXISTING_ID="$(importer_lookup_existing "${SNAPSHOT_NAME}" "${REGION}" || true)"
if [ -n "${EXISTING_ID}" ] && [ "${EXISTING_ID}" != "null" ]; then
	log "Found existing ${PROVIDER} image for '${SNAPSHOT_NAME}': ${EXISTING_ID}"
	"${PRINTF:-printf}" '%s\n' "${EXISTING_ID}"
	exit 0
fi

log "Registering '${SNAPSHOT_NAME}' on ${PROVIDER} (${REGION}) from ${IMAGE_URL}"
NEW_ID="$(importer_register_from_url "${SNAPSHOT_NAME}" "${IMAGE_URL}" "${REGION}")"
[ -n "${NEW_ID}" ] && [ "${NEW_ID}" != "null" ] || die "Failed to register '${SNAPSHOT_NAME}' on ${PROVIDER}"

log "Registered new ${PROVIDER} image ID: ${NEW_ID}"
"${PRINTF:-printf}" '%s\n' "${NEW_ID}"
