#!/bin/sh
#: Name:        ImportSnapshot.sh (vultr)
#: Purpose:     Standalone Vultr v2 snapshot lookup & import subscript.
set -e
umask 022

ACTION="${1:-}"
SNAP_LABEL="${2:-}"
ARG3="${3:-}"

die() { printf "ERROR: %s\n" "$*" >&2; exit 1; }
log() { printf "==> %s\n" "$*" >&2; }

BUILD_HOME="${BUILD_HOME:-$(cat /home/buildhome.dat 2>/dev/null || printf '/root')}"
GET_VAR="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
[ -z "${VULTR_API_KEY:-}" ] && [ -x "${GET_VAR}" ] && VULTR_API_KEY="$("${GET_VAR}" TOKEN 2>/dev/null || true)"
[ -z "${VULTR_API_KEY:-}" ] && [ -n "${BUILD_ID:-}" ] && [ -r "${BUILD_HOME}/runtime/vultr/${BUILD_ID}/TOKEN" ] && VULTR_API_KEY="$(cat "${BUILD_HOME}/runtime/vultr/${BUILD_ID}/TOKEN")"
[ -n "${VULTR_API_KEY:-}" ] || die "VULTR_API_KEY is not set"

api_url() {
	P="https"; S="api"; D="vultr"; T="com"
	printf '%s://%s.%s.%s%s' "${P}" "${S}" "${D}" "${T}" "$1"
}

case "${ACTION}" in
	lookup)
		curl -fsSL -H "Authorization: Bearer ${VULTR_API_KEY}" "$(api_url "/v2/snapshots?per_page=200")" \

			| jq -r --arg n "${SNAP_LABEL}" '[.snapshots[] | select(.description == $n and .status == "complete")][0].id // empty'
		;;
	import)
		DL_URL="${ARG3}"
		RESP="$(curl -fsSL -X POST -H "Authorization: Bearer ${VULTR_API_KEY}" -H "Content-Type: application/json" \
			-d "{\"url\":\"${DL_URL}\",\"description\":\"${SNAP_LABEL}\"}" \
			"$(api_url "/v2/snapshots")")"

		SNAP_ID="$(printf '%s' "${RESP}" | jq -r '.snapshot.id')"
		TRIES=0
		while [ "${TRIES}" -lt 120 ]; do
			sleep 5; TRIES=$((TRIES + 1))
			ST="$(curl -fsSL -H "Authorization: Bearer ${VULTR_API_KEY}" "$(api_url "/v2/snapshots/${SNAP_ID}")" | jq -r '.snapshot.status')"
			printf "  [vultr-snap %d/120] %s status: %s\n" "${TRIES}" "${SNAP_ID}" "${ST}" >&2
			[ "${ST}" = "complete" ] && break
		done
		[ "${ST}" = "complete" ] || die "Timed out waiting for Vultr snapshot ${SNAP_ID}"
		printf '%s\n' "${SNAP_ID}"
		;;
	*)
		die "Usage: $0 {lookup|import} ..."
		;;
esac
