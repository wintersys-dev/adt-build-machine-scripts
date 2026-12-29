#!/bin/sh
#: Name:        GetSnapshotImageID.sh
#: Purpose:     Generic orchestrator that delegates snapshot lookup & import to standalone
#:              provider subscripts under utilities/snapshot/providers/<provider>/ImportSnapshot.sh.
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     2.1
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
PROVIDERS_DIR="${PROVIDERS_DIR:-${SCRIPT_DIR}/providers}"
GET_VAR_SCRIPT="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

PROVIDER=""
SNAPSHOT_NAME=""
IMAGE_URL=""
REGION=""
BUILD_ID=""

die() { "${PRINTF:-printf}" "ERROR: %s\n" "$*" >&2; exit 1; }
log() { "${PRINTF:-printf}" "==> %s\n" "$*" >&2; }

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
case "${PROVIDER}" in *[!a-zA-Z0-9_-]*|"") die "Invalid provider: ${PROVIDER}" ;; esac

[ -n "${BUILD_ID}" ] || [ ! -r "${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER" ] || BUILD_ID="$("${CAT:-cat}" "${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER")"
[ -n "${REGION}" ] || { [ -x "${GET_VAR_SCRIPT}" ] && REGION="$("${GET_VAR_SCRIPT}" REGION 2>/dev/null || true)"; }
[ -n "${REGION}" ] || REGION="gb-lon"

# Auto-resolve APPLICATION_REPOSITORY_TOKEN from build config if not already exported
if [ -z "${APPLICATION_REPOSITORY_TOKEN:-}" ] && [ -x "${GET_VAR_SCRIPT}" ]; then
        APPLICATION_REPOSITORY_TOKEN="$("${GET_VAR_SCRIPT}" 'APPLICATION_REPOSITORY_TOKEN' 2>/dev/null || "${GET_VAR_SCRIPT}" 'GIT_PERSONAL_ACCESS_TOKEN' 2>/dev/null || true)"
fi
if [ -n "${APPLICATION_REPOSITORY_TOKEN:-}" ] && [ "${APPLICATION_REPOSITORY_TOKEN}" != "none" ]; then
        export APPLICATION_REPOSITORY_TOKEN
fi

SUBSCRIPT="${PROVIDERS_DIR}/${PROVIDER}/ImportSnapshotID.sh"
[ -x "${SUBSCRIPT}" ] || die "Provider subscript not found or not executable: ${SUBSCRIPT}"

export BUILD_HOME BUILD_ID REGION

EXISTING_ID="$("${SUBSCRIPT}" lookup "${SNAPSHOT_NAME}" "${REGION}" || true)"
if [ -n "${EXISTING_ID}" ] && [ "${EXISTING_ID}" != "null" ]; then
        log "Found existing ${PROVIDER} image for '${SNAPSHOT_NAME}': ${EXISTING_ID}"
        "${PRINTF:-printf}" '%s\n' "${EXISTING_ID}"
        exit 0
fi

log "Importing '${SNAPSHOT_NAME}' into ${PROVIDER} (${REGION})"
NEW_ID="$("${SUBSCRIPT}" import "${SNAPSHOT_NAME}" "${IMAGE_URL}" "${REGION}")"
[ -n "${NEW_ID}" ] && [ "${NEW_ID}" != "null" ] || die "Failed to import '${SNAPSHOT_NAME}' on ${PROVIDER}"

log "Registered new ${PROVIDER} image ID: ${NEW_ID}"
"${PRINTF:-printf}" '%s\n' "${NEW_ID}"


