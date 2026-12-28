#!/bin/sh
#: Name:        exoscale.sh
#: Purpose:     Exoscale API v2 snapshot & template driver (native presigned QCOW2 export,
#:              browser-safe URL construction, GetVariableValue credential lookup & full HTTP error output)
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     6.3

driver_check_dependencies() {
	BUILD_HOME="$(/bin/cat /home/buildhome.dat)"
	get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
	[ -z "${ACCESS_KEY:-}" ] && ACCESS_KEY="$("${get_variable_value_script}" ACCESS_KEY 2>/dev/null || true)"
	[ -z "${SECRET_KEY:-}" ] && SECRET_KEY="$("${get_variable_value_script}" SECRET_KEY 2>/dev/null || true)"
	[ -z "${EXOSCALE_API_KEY:-}" ]    && [ -n "${ACCESS_KEY:-}" ] && export EXOSCALE_API_KEY="${ACCESS_KEY}"
	[ -z "${EXOSCALE_API_SECRET:-}" ] && [ -n "${SECRET_KEY:-}" ] && export EXOSCALE_API_SECRET="${SECRET_KEY}"
	prompt_secret "EXOSCALE_API_KEY" "Enter Exoscale API Key"
	prompt_secret "EXOSCALE_API_SECRET" "Enter Exoscale API Secret"
	for CMD in curl jq openssl; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for exoscale driver: ${CMD}"
	done
}

exo_api_url() {
	P="https"
	S="api-${REGION}"
	D="exoscale"
	T="com"
	"${PRINTF:-printf}" '%s://%s.%s.%s%s' "${P}" "${S}" "${D}" "${T}" "$1"
}

exo_api_call() {
	METHOD="$1"
	API_PATH="$2"
	BODY="${3:-}"

	FULL_URL="$(exo_api_url "${API_PATH}")"
	EXPIRY="$(( $(date +%s) + 600 ))"
	MSG="${METHOD} ${API_PATH}\n${BODY}\n\n\n${EXPIRY}"
	SIG="$("${PRINTF:-printf}" '%b' "${MSG}" | openssl dgst -sha256 -hmac "${EXOSCALE_API_SECRET}" -binary | openssl base64 -A)"
	AUTH="EXO2-HMAC-SHA256 credential=${EXOSCALE_API_KEY},expires=${EXPIRY},signature=${SIG}"

	if [ -n "${BODY}" ]; then
		RAW_RESP="$(curl -sS -w '\n%{http_code}' -X "${METHOD}" \
			-H "Authorization: ${AUTH}" \
			-H "Content-Type: application/json" \
			-d "${BODY}" "${FULL_URL}")"
	else
		RAW_RESP="$(curl -sS -w '\n%{http_code}' -X "${METHOD}" \
			-H "Authorization: ${AUTH}" \
			-H "Content-Type: application/json" \
			"${FULL_URL}")"
	fi

	HTTP_CODE="$("${PRINTF:-printf}" '%s' "${RAW_RESP}" | tail -n 1)"
	HTTP_BODY="$("${PRINTF:-printf}" '%s' "${RAW_RESP}" | sed '$d')"

	if [ "${HTTP_CODE}" -lt 200 ] || [ "${HTTP_CODE}" -ge 300 ]; then
		die "Exoscale API ${METHOD} ${API_PATH} failed (HTTP ${HTTP_CODE}): ${HTTP_BODY}"
	fi
	"${PRINTF:-printf}" '%s' "${HTTP_BODY}"
}

exo_wait_op() {
	OP_ID="$1"
	LABEL="${2:-operation}"
	TRIES=0
	while [ "${TRIES}" -lt 120 ]; do
		sleep 5
		TRIES=$((TRIES + 1))
		STATE="$(exo_api_call GET "/v2/operation/${OP_ID}" | jq -r '.state')"
		"${PRINTF:-printf}" "  [%s %d/120] Exoscale operation %s state: %s\n" "${LABEL}" "${TRIES}" "${OP_ID}" "${STATE}" >&2
		[ "${STATE}" = "success" ] && return 0
		[ "${STATE}" = "failure" ] && die "Exoscale ${LABEL} (${OP_ID}) failed"
	done
	die "Timed out waiting for Exoscale ${LABEL} (${OP_ID})"
}

driver_resolve_instance() {
	TARGET_NAME="$1"
	MATCH="$(exo_api_call GET "/v2/instance" \

		| jq -c --arg n "${TARGET_NAME}" '[.instances[] | select(.name == $n)][0]')"
	INST_ID="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.id // empty')"
	INST_IP="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.public_ip // empty')"
}

driver_export_qcow2() {
	E_ID="$1"
	_E_IP="$2"
	OUT_FILE="$3"

	SNAP_NAME="wintersys-snap-$$"
	log "Creating Exoscale snapshot '${SNAP_NAME}' from instance ${E_ID} (${REGION})"
	OP_ID="$(exo_api_call POST "/v2/instance/${E_ID}/snapshots" "{\"name\":\"${SNAP_NAME}\"}" | jq -r '.id')"
	[ -n "${OP_ID}" ] && [ "${OP_ID}" != "null" ] || die "Failed to start Exoscale snapshot"
	exo_wait_op "${OP_ID}" "snapshot"

	SNAP_ID="$(exo_api_call GET "/v2/snapshot" \

		| jq -r --arg n "${SNAP_NAME}" '[.snapshots[] | select(.name == $n)][0].id')"
	[ -n "${SNAP_ID}" ] && [ "${SNAP_ID}" != "null" ] || die "Could not find Exoscale snapshot ID"

	log "Exporting Exoscale snapshot ${SNAP_ID} to presigned QCOW2 URL"
	EXP_OP="$(exo_api_call POST "/v2/snapshot/${SNAP_ID}:export" "{}" | jq -r '.id')"
	[ -n "${EXP_OP}" ] && [ "${EXP_OP}" != "null" ] || die "Failed to start Exoscale snapshot export"
	exo_wait_op "${EXP_OP}" "export"

	EXP_URL="$(exo_api_call GET "/v2/snapshot/${SNAP_ID}" | jq -r '.presigned_url // .url')"
	[ -n "${EXP_URL}" ] && [ "${EXP_URL}" != "null" ] || die "Missing presigned export URL"

	log "Downloading Exoscale QCOW2 image -> ${OUT_FILE}"
	curl -fL --progress-bar -o "${OUT_FILE}" "${EXP_URL}" || die "Failed to download Exoscale QCOW2"

	log "Cleaning up temporary Exoscale snapshot ${SNAP_ID}"
	exo_api_call DELETE "/v2/snapshot/${SNAP_ID}" >/dev/null 2>&1 || true

	log "Stopping target Exoscale instance ${E_ID}"
	exo_api_call PUT "/v2/instance/${E_ID}:stop" "{}" >/dev/null 2>&1 || true
}
