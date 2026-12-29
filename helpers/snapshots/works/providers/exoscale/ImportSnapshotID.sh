#!/bin/sh
#: Name:        ImportSnapshot.sh (exoscale)
#: Purpose:     Standalone Exoscale v2 template lookup & import subscript.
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
[ -z "${EXOSCALE_API_KEY:-}" ]    && [ -x "${GET_VAR}" ] && EXOSCALE_API_KEY="$("${GET_VAR}" ACCESS_KEY 2>/dev/null || true)"
[ -z "${EXOSCALE_API_SECRET:-}" ] && [ -x "${GET_VAR}" ] && EXOSCALE_API_SECRET="$("${GET_VAR}" SECRET_KEY 2>/dev/null || true)"
[ -n "${EXOSCALE_API_KEY:-}" ] && [ -n "${EXOSCALE_API_SECRET:-}" ] || die "Exoscale API credentials not set"

exo_call() {
	METHOD="$1"; API_PATH="$2"; BODY="${3:-}"; REG="${4:-${REGION:-ch-gva-2}}"
	P="https"; S="api-${REG}"; D="exoscale"; T="com"
	EXPIRY="$(( $(date +%s) + 600 ))"
	MSG="${METHOD} ${API_PATH}\n${BODY}\n\n\n${EXPIRY}"
	SIG="$(printf '%b' "${MSG}" | openssl dgst -sha256 -hmac "${EXOSCALE_API_SECRET}" -binary | openssl base64 -A)"
	AUTH="EXO2-HMAC-SHA256 credential=${EXOSCALE_API_KEY},expires=${EXPIRY},signature=${SIG}"
	if [ -n "${BODY}" ]; then
		curl -fsSL -X "${METHOD}" -H "Authorization: ${AUTH}" -H "Content-Type: application/json" -d "${BODY}" "${P}://${S}.${D}.${T}${API_PATH}"
	else
		curl -fsSL -X "${METHOD}" -H "Authorization: ${AUTH}" "${P}://${S}.${D}.${T}${API_PATH}"
	fi
}

case "${ACTION}" in
	lookup)
		exo_call GET "/v2/template?visibility=private" "" "${ARG3}" \

			| jq -r --arg n "${SNAP_LABEL}" '[.templates[] | select(.name == $n)][0].id // empty'
		;;
	import)
		DL_URL="${ARG3}"; TARGET_REGION="${ARG4}"
		CHECKSUM="$(curl -fsSL "${DL_URL}.sha256" | awk '{print $1}')"
		[ -n "${CHECKSUM}" ] || die "Could not fetch SHA-256 checksum from ${DL_URL}.sha256"

		OP_ID="$(exo_call POST "/v2/template" \
			"{\"name\":\"${SNAP_LABEL}\",\"description\":\"Wintersys ADT Golden Image\",\"url\":\"${DL_URL}\",\"checksum\":\"${CHECKSUM}\",\"boot-mode\":\"legacy\",\"password-enabled\":false,\"ssh-key-enabled\":true}" \
			"${TARGET_REGION}" | jq -r '.id')"

		TRIES=0
		while [ "${TRIES}" -lt 120 ]; do
			sleep 5; TRIES=$((TRIES + 1))
			ST="$(exo_call GET "/v2/operation/${OP_ID}" "" "${TARGET_REGION}" | jq -r '.state')"
			printf "  [exo-template %d/120] operation %s state: %s\n" "${TRIES}" "${OP_ID}" "${ST}" >&2
			[ "${ST}" = "success" ] && break
			[ "${ST}" = "failure" ] && die "Exoscale template registration failed"
		done
		"$0" lookup "${SNAP_LABEL}" "${TARGET_REGION}"
		;;
	*)
		die "Usage: $0 {lookup|import} ..."
		;;
esac
