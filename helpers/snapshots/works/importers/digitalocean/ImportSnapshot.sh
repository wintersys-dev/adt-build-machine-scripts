#!/bin/sh
#: Name:        ImportSnapshot.sh (digitalocean)
#: Purpose:     Standalone DigitalOcean v2 custom image lookup & import subscript.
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
[ -z "${DIGITALOCEAN_ACCESS_TOKEN:-}" ] && [ -x "${GET_VAR}" ] && DIGITALOCEAN_ACCESS_TOKEN="$("${GET_VAR}" TOKEN 2>/dev/null || true)"
[ -z "${DIGITALOCEAN_ACCESS_TOKEN:-}" ] && [ -n "${BUILD_ID:-}" ] && [ -r "${BUILD_HOME}/runtime/digitalocean/${BUILD_ID}/TOKEN" ] && DIGITALOCEAN_ACCESS_TOKEN="$(cat "${BUILD_HOME}/runtime/digitalocean/${BUILD_ID}/TOKEN")"
[ -n "${DIGITALOCEAN_ACCESS_TOKEN:-}" ] || die "DIGITALOCEAN_ACCESS_TOKEN is not set"

api_url() {
	P="https"; S="api"; D="digitalocean"; T="com"
	printf '%s://%s.%s.%s%s' "${P}" "${S}" "${D}" "${T}" "$1"
}

case "${ACTION}" in
	lookup)
		curl -fsSL -H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" "$(api_url "/v2/images?private=true&per_page=200")" \

			| jq -r --arg n "${SNAP_LABEL}" '[.images[] | select(.name == $n and .status == "available")][0].id // empty'
		;;
	import)
		DL_URL="${ARG3}"; TARGET_REGION="${ARG4}"
		RESP="$(curl -fsSL -X POST -H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" -H "Content-Type: application/json" \
			-d "{\"name\":\"${SNAP_LABEL}\",\"url\":\"${DL_URL}\",\"distribution\":\"Debian\",\"region\":\"${TARGET_REGION}\",\"description\":\"Wintersys ADT Golden Image\"}" \
			"$(api_url "/v2/images")")"

		IMG_ID="$(printf '%s' "${RESP}" | jq -r '.image.id')"
		TRIES=0
		while [ "${TRIES}" -lt 120 ]; do
			sleep 5; TRIES=$((TRIES + 1))
			ST="$(curl -fsSL -H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" "$(api_url "/v2/images/${IMG_ID}")" | jq -r '.image.status')"
			printf "  [do-image %d/120] %s status: %s\n" "${TRIES}" "${IMG_ID}" "${ST}" >&2
			[ "${ST}" = "available" ] && break
		done
		[ "${ST}" = "available" ] || die "Timed out waiting for DigitalOcean image ${IMG_ID}"
		printf '%s\n' "${IMG_ID}"
		;;
	*)
		die "Usage: $0 {lookup|import} ..."
		;;
esac
