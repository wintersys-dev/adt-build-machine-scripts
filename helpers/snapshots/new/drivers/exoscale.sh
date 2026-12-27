#!/bin/sh
#: Name:        exoscale.sh
#: Purpose:     CLI-free Exoscale API v2 + SOS SigV4 driver for TransferSnapshot.sh
#: Author:      Peter Winter
#: Date:        27/12/2026
#: Version:     2.0

. "${SCRIPT_DIR}/s3_sigv4.sh"

driver_check_dependencies() {
	[ -n "${EXOSCALE_API_KEY:-}" ] && [ -n "${EXOSCALE_API_SECRET:-}" ] \
		|| die "EXOSCALE_API_KEY and EXOSCALE_API_SECRET must be set"
	for CMD in curl jq openssl; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for exoscale driver: ${CMD}"
	done
}

exo_api_call() {
	METHOD="$1"
	EXO_ZONE="$2"
	API_PATH="$3"
	BODY="${4:-}"

	PROTO="https://"
	HOST="api-${EXO_ZONE}.exoscale.com"
	EXPIRY="$(( $(date +%s) + 600 ))"
	MSG="${METHOD} ${API_PATH}\n${BODY}\n\n\n${EXPIRY}"
	SIG="$(printf '%b' "${MSG}" | openssl dgst -sha256 -hmac "${EXOSCALE_API_SECRET}" -binary | openssl base64 -A)"
	AUTH_HDR="EXO2-HMAC-SHA256 credential=${EXOSCALE_API_KEY},expires=${EXPIRY},signature=${SIG}"

	if [ -n "${BODY}" ]; then
		curl -fsSL -X "${METHOD}" -H "Authorization: ${AUTH_HDR}" -H "Content-Type: application/json" \
			-d "${BODY}" "${PROTO}${HOST}${API_PATH}"
	else
		curl -fsSL -X "${METHOD}" -H "Authorization: ${AUTH_HDR}" "${PROTO}${HOST}${API_PATH}"
	fi
}

exo_wait_op() {
	EXO_ZONE="$1"
	OP_ID="$2"
	TRIES=0
	while [ "${TRIES}" -lt 120 ]; do
		sleep 5
		TRIES=$((TRIES + 1))
		STATE="$(exo_api_call GET "${EXO_ZONE}" "/v2/operation/${OP_ID}" | jq -r '.state')"
		[ "${STATE}" = "success" ] && return 0
		[ "${STATE}" = "failure" ] && die "Exoscale async operation ${OP_ID} failed"
	done
	die "Timed out waiting for Exoscale operation ${OP_ID}"
}

driver_export_qcow2() {
	EXO_INST="$1"
	OUT_QCOW2="$2"
	EXO_ZONE="${DST_REGION:-ch-gva-2}"

	SNAP_NAME="wintersys-export-$$"
	log "Creating Exoscale snapshot '${SNAP_NAME}' from instance ${EXO_INST} (${EXO_ZONE})"
	OP_JSON="$(exo_api_call POST "${EXO_ZONE}" "/v2/instance/${EXO_INST}/snapshots" "{\"name\":\"${SNAP_NAME}\"}")" \
		|| die "Failed to trigger Exoscale snapshot"
	OP_ID="$("${PRINTF:-printf}" '%s' "${OP_JSON}" | jq -r '.id')"
	exo_wait_op "${EXO_ZONE}" "${OP_ID}"

	SNAP_ID="$(exo_api_call GET "${EXO_ZONE}" "/v2/snapshot" \

		| jq -r --arg n "${SNAP_NAME}" '[.snapshots[] | select(.name == $n)][0].id')"
	[ -n "${SNAP_ID}" ] && [ "${SNAP_ID}" != "null" ] || die "Could not find Exoscale snapshot ID for ${SNAP_NAME}"

	EXP_OP="$(exo_api_call POST "${EXO_ZONE}" "/v2/snapshot/${SNAP_ID}:export" "{}")" \
		|| die "Failed to initiate Exoscale snapshot export"
	EXP_OP_ID="$("${PRINTF:-printf}" '%s' "${EXP_OP}" | jq -r '.id')"
	exo_wait_op "${EXO_ZONE}" "${EXP_OP_ID}"

	EXPORT_URL="$(exo_api_call GET "${EXO_ZONE}" "/v2/snapshot/${SNAP_ID}" | jq -r '.presigned_url // .url')"
	[ -n "${EXPORT_URL}" ] && [ "${EXPORT_URL}" != "null" ] || die "Missing presigned URL for Exoscale snapshot ${SNAP_ID}"

	log "Downloading exported QCOW2 from Exoscale"
	curl -fsSL -o "${OUT_QCOW2}" "${EXPORT_URL}" || die "Failed to download Exoscale QCOW2"

	exo_api_call DELETE "${EXO_ZONE}" "/v2/snapshot/${SNAP_ID}" >/dev/null 2>&1 || true
}

driver_import_qcow2() {
	IN_QCOW2="$1"
	QCOW_SHA="$2"
	TPL_NAME="$3"
	EXO_ZONE="${4:-ch-gva-2}"
	SOS_BUCKET="${5:-wintersys-snapshots}"

	SOS_HOST="sos-${EXO_ZONE}.exo.io"
	OBJ_URI="/${SOS_BUCKET}/${TPL_NAME}.qcow2"

	log "Uploading ${TPL_NAME}.qcow2 to Exoscale SOS (${SOS_HOST}${OBJ_URI})"
	s3_sigv4_request PUT "${SOS_HOST}" "${OBJ_URI}" "${EXO_ZONE}" \
		"${EXOSCALE_API_KEY}" "${EXOSCALE_API_SECRET}" "${IN_QCOW2}" "public-read" \
		|| die "Failed to upload QCOW2 to Exoscale SOS"

	PROTO="https://"
	TPL_URL="${PROTO}${SOS_HOST}${OBJ_URI}"
	REQ_BODY="$(jq -n --arg name "${TPL_NAME}" --arg url "${TPL_URL}" --arg sha "${QCOW_SHA}" \
		'{name: $name, url: $url, checksum: $sha, default_user: "root", boot_mode: "legacy"}')"

	log "Registering Exoscale Custom Template '${TPL_NAME}' in ${EXO_ZONE}"
	OP_JSON="$(exo_api_call POST "${EXO_ZONE}" "/v2/template" "${REQ_BODY}")" \
		|| die "Exoscale template registration failed"
	OP_ID="$("${PRINTF:-printf}" '%s' "${OP_JSON}" | jq -r '.id')"
	exo_wait_op "${EXO_ZONE}" "${OP_ID}"

	s3_sigv4_request DELETE "${SOS_HOST}" "${OBJ_URI}" "${EXO_ZONE}" \
		"${EXOSCALE_API_KEY}" "${EXOSCALE_API_SECRET}"

	exo_api_call GET "${EXO_ZONE}" "/v2/template?visibility=private" \

		| jq -r --arg n "${TPL_NAME}" '[.templates[] | select(.name == $n)][0].id'
}


