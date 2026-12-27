#!/bin/sh
#: Name:        vultr.sh
#: Purpose:     CLI-free Vultr API v2 + Object Storage SigV4 driver for TransferSnapshot.sh
#: Author:      Peter Winter
#: Date:        27/12/2026
#: Version:     2.0

. "${SCRIPT_DIR}/s3_sigv4.sh"

driver_check_dependencies() {
	[ -n "${VULTR_API_KEY:-}" ] || die "VULTR_API_KEY must be set"
	for CMD in curl jq openssl ssh ssh-keyscan qemu-img; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for vultr driver: ${CMD}"
	done
}

vultr_api_call() {
	METHOD="$1"
	API_PATH="$2"
	BODY="${3:-}"

	PROTO="https://"
	HOST="https://vultr.com"
	AUTH_HDR="Authorization: Bearer ${VULTR_API_KEY}"

	if [ -n "${BODY}" ]; then
		curl -fsSL -X "${METHOD}" -H "${AUTH_HDR}" -H "Content-Type: application/json" \
			-d "${BODY}" "${PROTO}${HOST}${API_PATH}"
	else
		curl -fsSL -X "${METHOD}" -H "${AUTH_HDR}" "${PROTO}${HOST}${API_PATH}"
	fi
}

driver_export_qcow2() {
	VULTR_ID="$1"
	OUT_QCOW2="$2"

	VULTR_IP="$(vultr_api_call GET "/v2/instances/${VULTR_ID}" | jq -r '.instance.main_ip')"
	[ -n "${VULTR_IP}" ] && [ "${VULTR_IP}" != "null" ] || die "Unable to resolve main_ip for Vultr ${VULTR_ID}"

	log "Booting Vultr instance ${VULTR_ID} into Rescue Mode"
	vultr_api_call POST "/v2/instances/${VULTR_ID}/rescue" "{}" >/dev/null \
		|| die "Failed to boot Vultr instance into Rescue Mode"

	TRIES=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 5
		TRIES=$((TRIES + 1))
		if ssh-keyscan -T 3 "${VULTR_IP}" >/dev/null 2>&1; then
			break
		fi
	done
	[ "${TRIES}" -lt 60 ] || die "Timed out waiting for Vultr Rescue SSH on ${VULTR_IP}"

	log "Streaming /dev/vda from ${VULTR_IP} to ${OUT_QCOW2}"
	ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
		"root@${VULTR_IP}" "dd if=/dev/vda bs=4M status=none" \
		| qemu-img convert -f raw -O qcow2 -c /dev/stdin "${OUT_QCOW2}" \
		|| die "Failed to stream and convert Vultr disk"

	vultr_api_call POST "/v2/instances/${VULTR_ID}/halt" "{}" >/dev/null 2>&1 || true
}

driver_import_qcow2() {
	IN_QCOW2="$1"
	_SHA256="$2"
	SNAP_DESC="$3"
	_REGION="$4"
	OBJ_BUCKET="${5:-wintersys-snapshots}"

	[ -n "${VULTR_OBJ_ACCESS_KEY:-}" ] && [ -n "${VULTR_OBJ_SECRET_KEY:-}" ] \
		|| die "VULTR_OBJ_ACCESS_KEY and VULTR_OBJ_SECRET_KEY must be set for Vultr import"

	CLUSTER_HOST="${VULTR_OBJ_CLUSTER:https://vultrobjects.com}"
	OBJ_HOST="${OBJ_BUCKET}.${CLUSTER_HOST}"
	OBJ_URI="/${SNAP_DESC}.qcow2"

	log "Staging ${SNAP_DESC}.qcow2 to Vultr Object Storage (${OBJ_HOST})"
	s3_sigv4_request PUT "${OBJ_HOST}" "${OBJ_URI}" "us-east-1" \
		"${VULTR_OBJ_ACCESS_KEY}" "${VULTR_OBJ_SECRET_KEY}" "${IN_QCOW2}" "public-read" \
		|| die "Failed to upload QCOW2 to Vultr Object Storage"

	PROTO="https://"
	SNAP_URL="${PROTO}${OBJ_HOST}${OBJ_URI}"
	REQ_BODY="$(jq -n --arg url "${SNAP_URL}" --arg desc "${SNAP_DESC}" \
		'{url: $url, description: $desc}')"

	log "Creating Vultr Snapshot '${SNAP_DESC}' from ${SNAP_URL}"
	RESP_JSON="$(vultr_api_call POST "/v2/snapshots" "${REQ_BODY}")" || die "Vultr snapshot creation failed"
	SNAP_ID="$("${PRINTF:-printf}" '%s' "${RESP_JSON}" | jq -r '.snapshot.id')"
	[ -n "${SNAP_ID}" ] && [ "${SNAP_ID}" != "null" ] || die "Missing snapshot.id in Vultr response"

	TRIES=0
	while [ "${TRIES}" -lt 120 ]; do
		sleep 10
		TRIES=$((TRIES + 1))
		STATUS="$(vultr_api_call GET "/v2/snapshots/${SNAP_ID}" | jq -r '.snapshot.status')"
		[ "${STATUS}" = "complete" ] && break
		[ "${STATUS}" = "deleted" ] && die "Vultr snapshot failed during import"
	done

	s3_sigv4_request DELETE "${OBJ_HOST}" "${OBJ_URI}" "us-east-1" \
		"${VULTR_OBJ_ACCESS_KEY}" "${VULTR_OBJ_SECRET_KEY}"

	"${PRINTF:-printf}" '%s\n' "${SNAP_ID}"
}


