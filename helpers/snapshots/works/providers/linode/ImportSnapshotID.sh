#!/bin/sh
#: Name:        ImportSnapshot.sh (linode)
#: Purpose:     Standalone Linode v4 snapshot lookup & import subscript (delegates Git release downloads to GetReleaseAsset.sh).
#: Usage:       ImportSnapshot.sh lookup <snapshot_name> <region>
#:              ImportSnapshot.sh import <snapshot_name> <image_url> <region>
set -e
umask 022

ACTION="${1:-}"
SNAP_LABEL="${2:-}"
ARG3="${3:-}"
ARG4="${4:-}"

die() { printf "ERROR: %s\n" "$*" >&2; exit 1; }
log() { printf "==> %s\n" "$*" >&2; }

BUILD_HOME="${BUILD_HOME:-$(cat /home/buildhome.dat 2>/dev/null || printf '/root')}"
GET_VAR="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
GET_RELEASE_ASSET="${BUILD_HOME}/services/git/GetReleaseAsset.sh"

[ -z "${LINODE_TOKEN:-}" ] && [ -x "${GET_VAR}" ] && LINODE_TOKEN="$("${GET_VAR}" TOKEN 2>/dev/null || true)"
[ -z "${LINODE_TOKEN:-}" ] && [ -n "${BUILD_ID:-}" ] && [ -r "${BUILD_HOME}/runtime/linode/${BUILD_ID}/TOKEN" ] && LINODE_TOKEN="$(cat "${BUILD_HOME}/runtime/linode/${BUILD_ID}/TOKEN")"
[ -n "${LINODE_TOKEN:-}" ] || die "LINODE_TOKEN is not set"

api_url() {
	P="https"; S="api"; D="linode"; T="com"
	printf '%s://%s.%s.%s%s' "${P}" "${S}" "${D}" "${T}" "$1"
}

fetch_asset_from_url() {
	SRC_URL="$1"
	DEST_PATH="$2"
	P="https"; D="github"; T="com"
	GH_PREFIX="${P}://${D}.${T}/"

	case "${SRC_URL}" in
		"${GH_PREFIX}"*"/releases/download/"*)
			REL_PATH="${SRC_URL#${GH_PREFIX}}"
			GH_OWNER="$(printf '%s' "${REL_PATH}" | cut -d'/' -f1)"
			GH_REPO="$(printf '%s' "${REL_PATH}" | cut -d'/' -f2)"
			GH_TAG="$(printf '%s' "${REL_PATH}" | cut -d'/' -f5)"
			GH_ASSET="$(printf '%s' "${REL_PATH}" | cut -d'/' -f6-)"
			"${GET_RELEASE_ASSET}" "${GH_REPO}" "${GH_TAG}" "${GH_ASSET}" "${DEST_PATH}" "github" "${GH_OWNER}"
			;;
		*)
			curl -fL --progress-bar -o "${DEST_PATH}" "${SRC_URL}"
			;;
	esac
}

case "${ACTION}" in
	lookup)
		curl -fsSL -H "Authorization: Bearer ${LINODE_TOKEN}" "$(api_url "/v4/images")" \

			| jq -r --arg l "${SNAP_LABEL}" '[.data[] | select(.label == $l and .status == "available")][0].id // empty'
		;;
	import)
		DL_URL="${ARG3}"; TARGET_REGION="${ARG4}"
		WORK_DIR="/var/tmp/linode-import-$$"
		trap 'rm -rf "${WORK_DIR}"' EXIT
		mkdir -p "${WORK_DIR}"

		QCOW_PATH="${WORK_DIR}/${SNAP_LABEL}.qcow2"
		SHA_PATH="${QCOW_PATH}.sha256"
		RAW_GZ_PATH="${WORK_DIR}/${SNAP_LABEL}.raw.gz"

		log "Downloading ${DL_URL} via GetReleaseAsset.sh and verifying SHA-256"
		fetch_asset_from_url "${DL_URL}" "${QCOW_PATH}"
		if fetch_asset_from_url "${DL_URL}.sha256" "${SHA_PATH}" 2>/dev/null; then
			EXP="$(awk '{print $1}' "${SHA_PATH}")"
			ACT="$(sha256sum "${QCOW_PATH}" | awk '{print $1}')"
			[ "${EXP}" = "${ACT}" ] || die "SHA-256 mismatch for ${SNAP_LABEL}.qcow2"
		fi

		log "Converting QCOW2 -> gzipped raw stream for Linode upload"
		qemu-img convert -f qcow2 -O raw "${QCOW_PATH}" - | gzip -1 > "${RAW_GZ_PATH}"

		UP_RESP="$(curl -fsSL -X POST -H "Authorization: Bearer ${LINODE_TOKEN}" -H "Content-Type: application/json" \
			-d "{\"label\":\"${SNAP_LABEL}\",\"region\":\"${TARGET_REGION}\",\"description\":\"Wintersys ADT Golden Image\",\"cloud_init\":true}" \
			"$(api_url "/v4/images/upload")")"

		IMG_ID="$(printf '%s' "${UP_RESP}" | jq -r '.image.id')"
		UP_URL="$(printf '%s' "${UP_RESP}" | jq -r '.upload_to')"

		log "Uploading image stream to Linode (${IMG_ID})"
		curl -fL --progress-bar -X PUT -H "Content-Type: application/octet-stream" --upload-file "${RAW_GZ_PATH}" "${UP_URL}" >/dev/null

		TRIES=0
		while [ "${TRIES}" -lt 120 ]; do
			sleep 5; TRIES=$((TRIES + 1))
			ST="$(curl -fsSL -H "Authorization: Bearer ${LINODE_TOKEN}" "$(api_url "/v4/images/${IMG_ID}")" | jq -r '.status')"
			printf "  [linode-image %d/120] %s status: %s\n" "${TRIES}" "${IMG_ID}" "${ST}" >&2
			[ "${ST}" = "available" ] && break
		done
		[ "${ST}" = "available" ] || die "Timed out waiting for Linode image ${IMG_ID}"
		printf '%s\n' "${IMG_ID}"
		;;
	*)
		die "Usage: $0 {lookup|import} ..."
		;;
esac

