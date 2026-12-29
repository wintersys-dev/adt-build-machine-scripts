#!/bin/sh
#: Name:        exoscale.sh
#: Purpose:     Exoscale v2 native snapshot & template driver (info & snapshot actions).
set -e

ACTION="$1"; MACHINE_ID="$2"; SNAP_LABEL="${3:-}"
GET_VAR="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
ACCESS_KEY="$("${GET_VAR}" ACCESS_KEY)"
SECRET_KEY="$("${GET_VAR}" SECRET_KEY)"

exo_call() {
	METHOD="$1"; API_PATH="$2"; BODY="${3:-}"
	P="https"; S="api-${REGION}"; D="exoscale"; T="com"
	EXPIRY="$(( $(date +%s) + 600 ))"
	MSG="${METHOD} ${API_PATH}\n${BODY}\n\n\n${EXPIRY}"
	SIG="$(printf '%b' "${MSG}" | openssl dgst -sha256 -hmac "${SECRET_KEY}" -binary | openssl base64 -A)"
	AUTH="EXO2-HMAC-SHA256 credential=${ACCESS_KEY},expires=${EXPIRY},signature=${SIG}"
	if [ -n "${BODY}" ]; then
		curl -fsSL -X "${METHOD}" -H "Authorization: ${AUTH}" -H "Content-Type: application/json" -d "${BODY}" "${P}://${S}.${D}.${T}${API_PATH}"
	else
		curl -fsSL -X "${METHOD}" -H "Authorization: ${AUTH}" "${P}://${S}.${D}.${T}${API_PATH}"
	fi
}

case "${ACTION}" in
	info)
		JSON="$(exo_call GET "/v2/instance/${MACHINE_ID}")"
		printf '%s|%s\n' "$(printf '%s' "${JSON}" | jq -r '.name')" "$(printf '%s' "${JSON}" | jq -r '.public_ip')"
		;;
	snapshot)
		exo_call POST "/v2/instance/${MACHINE_ID}/snapshots" "{\"name\":\"${SNAP_LABEL}\"}" >/dev/null
		SNAP_ID=""
		while [ -z "${SNAP_ID}" ]; do
			sleep 5
			SNAP_ID="$(exo_call GET "/v2/snapshot" | jq -r --arg n "${SNAP_LABEL}" '[.snapshots[] | select(.name == $n)][0].id // empty')"
		done
		while [ "$(exo_call GET "/v2/snapshot/${SNAP_ID}" | jq -r '.state')" != "exported" ]; do sleep 5; done

		exo_call POST "/v2/template" \
			"{\"name\":\"${SNAP_LABEL}\",\"description\":\"Wintersys ADT Golden Image\",\"snapshot\":{\"id\":\"${SNAP_ID}\"},\"boot-mode\":\"legacy\",\"password-enabled\":false,\"ssh-key-enabled\":true}" >/dev/null
		TMPL_ID=""
		while [ -z "${TMPL_ID}" ]; do
			sleep 5
			TMPL_ID="$(exo_call GET "/v2/template?visibility=private" | jq -r --arg n "${SNAP_LABEL}" '[.templates[] | select(.name == $n)][0].id // empty')"
		done
		printf '%s\n' "${TMPL_ID}"
		;;
esac
