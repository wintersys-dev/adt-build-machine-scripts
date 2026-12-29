#!/bin/sh
#: Name:        GetSnapshotImageID.sh
#: Purpose:     Resolves or registers a cloudhost-scoped golden snapshot -> native Image ID.
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     2.1
set -e
umask 022

BUILD_HOME="$(cat /home/buildhome.dat 2>/dev/null || printf '/root')"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROVIDERS_DIR="${PROVIDERS_DIR:-${SCRIPT_DIR}/providers}"
GET_VAR_SCRIPT="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

PROVIDER=""; SNAPSHOT_NAME=""; IMAGE_URL=""; REGION=""; BUILD_ID=""
die() { "${PRINTF:-printf}" "ERROR: %s\n" "$*" >&2; exit 1; }
log() { "${PRINTF:-printf}" "==> %s\n" "$*" >&2; }

while [ "$#" -gt 0 ]; do
	case "$1" in
		--provider)  PROVIDER="$2"; shift 2 ;;
		--name)      SNAPSHOT_NAME="$2"; shift 2 ;;
		--image-url) IMAGE_URL="$2"; shift 2 ;;
		--region)    REGION="$2"; shift 2 ;;
		--build-id)  BUILD_ID="$2"; shift 2 ;;
		*)           die "Unknown argument: $1" ;;
	esac
done

[ -n "${PROVIDER}" ] && [ -n "${SNAPSHOT_NAME}" ] && [ -n "${IMAGE_URL}" ] || die "--provider, --name, and --image-url are required"
[ -n "${BUILD_ID}" ] || [ ! -r "${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER" ] || BUILD_ID="$("${CAT:-cat}" "${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER")"
[ -n "${REGION}" ] || { [ -x "${GET_VAR_SCRIPT}" ] && REGION="$("${GET_VAR_SCRIPT}" REGION 2>/dev/null || true)"; }
[ -n "${REGION}" ] || REGION="gb-lon"

if [ -z "${APPLICATION_REPOSITORY_TOKEN:-}" ] && [ -x "${GET_VAR_SCRIPT}" ]; then
	APPLICATION_REPOSITORY_TOKEN="$("${GET_VAR_SCRIPT}" 'APPLICATION_REPOSITORY_TOKEN' 2>/dev/null || true)"
fi
[ -n "${APPLICATION_REPOSITORY_TOKEN:-}" ] && [ "${APPLICATION_REPOSITORY_TOKEN}" != "none" ] && export APPLICATION_REPOSITORY_TOKEN

SUBSCRIPT="${PROVIDERS_DIR}/${PROVIDER}/ImportSnapshot.sh"
[ -x "${SUBSCRIPT}" ] || die "Provider subscript not found: ${SUBSCRIPT}"
export BUILD_HOME BUILD_ID REGION

EXISTING_ID="$("${SUBSCRIPT}" lookup "${SNAPSHOT_NAME}" "${REGION}" || true)"
if [ -n "${EXISTING_ID}" ] && [ "${EXISTING_ID}" != "null" ]; then
	log "Found existing ${PROVIDER} image: ${EXISTING_ID}"
	"${PRINTF:-printf}" '%s\n' "${EXISTING_ID}"
	exit 0
fi

NEW_ID="$("${SUBSCRIPT}" import "${SNAPSHOT_NAME}" "${IMAGE_URL}" "${REGION}")"
[ -n "${NEW_ID}" ] && [ "${NEW_ID}" != "null" ] || die "Failed to import '${SNAPSHOT_NAME}'"
"${PRINTF:-printf}" '%s\n' "${NEW_ID}"
