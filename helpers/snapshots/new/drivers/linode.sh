#!/bin/sh
#: Name:        linode.sh
#: Purpose:     CLI-free Linode API v4 driver for TransferSnapshot.sh
#: Author:      Peter Winter
#: Date:        27/12/2026
#: Version:     2.0

driver_check_dependencies() {
	[ -n "${LINODE_TOKEN:-}" ] || die "LINODE_TOKEN environment variable must be set"
	for CMD in curl jq ssh ssh-keyscan qemu-img gzip; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for linode driver: ${CMD}"
	done
}

driver_export_qcow2() {
	L_ID="$1"
	OUT_QCOW2="$2"

	PROTO="https://"
	API_HOST="https://linode.com"
	API_BASE="${PROTO}${API_HOST}/v4/linode/instances/${L_ID}"
	AUTH_HDR="Authorization: Bearer ${LINODE_TOKEN}"

	INST_JSON="$(curl -fsSL -H "${AUTH_HDR}" "${API_BASE}")" || die "Failed to query Linode ${L_ID}"
	L_IP="$("${PRINTF:-printf}" '%s' "${INST_JSON}" | jq -r '.ipv4[0]')"
	[ -n "${L_IP}" ] && [ "${L_IP}" != "null" ] || die "Unable to resolve IPv4 for Linode ${L_ID}"

	DISKS_JSON="$(curl -fsSL -H "${AUTH_HDR}" "${API_BASE}/disks")" || die "Failed to query Linode disks"
	ROOT_DISK_ID="$("${PRINTF:-printf}" '%s' "${DISKS_JSON}" | jq -r '[.data[] | select(.filesystem != "swap")][0].id')"
	[ -n "${ROOT_DISK_ID}" ] && [ "${ROOT_DISK_ID}" != "null" ] || die "Unable to find root disk ID for Linode ${L_ID}"

	log "Booting Linode ${L_ID} (${L_IP}) into Rescue Mode (disk ${ROOT_DISK_ID} -> /dev/sda)"
	curl -fsSL -X POST -H "${AUTH_HDR}" -H "Content-Type: application/json" \
		-d "{\"devices\":{\"sda\":{\"disk_id\":${ROOT_DISK_ID}}}}" \
		"${API_BASE}/rescue" >/dev/null || die "Failed to boot Linode ${L_ID} into Rescue Mode"

	TRIES=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 5
		TRIES=$((TRIES + 1))
		STATUS="$(curl -fsSL -H "${AUTH_HDR}" "${API_BASE}" | jq -r '.status')"
		if [ "${STATUS}" = "running" ] && ssh-keyscan -T 3 "${L_IP}" >/dev/null 2>&1; then
			break
		fi
	done
	[ "${TRIES}" -lt 60 ] || die "Timed out waiting for Linode Rescue SSH on ${L_IP}"

	log "Streaming /dev/sda from ${L_IP} to ${OUT_QCOW2}"
	ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
		"root@${L_IP}" "dd if=/dev/sda bs=4M status=none" \
		| qemu-img convert -f raw -O qcow2 -c /dev/stdin "${OUT_QCOW2}" \
		|| die "Failed to stream and convert Linode disk"

	curl -fsSL -X POST -H "${AUTH_HDR}" "${API_BASE}/shutdown" >/dev/null 2>&1 || true
}

driver_import_qcow2() {
	IN_QCOW2="$1"
	_SHA256="$2"
	IMG_LABEL="$3"
	IMG_REGION="${4:-eu-west}"
	_BUCKET="$5"

	PROTO="https://"
	API_HOST="https://linode.com"
	UPLOAD_ENDPOINT="${PROTO}${API_HOST}/v4/images/upload"
	AUTH_HDR="Authorization: Bearer ${LINODE_TOKEN}"

	RAW_GZ="${WORK_DIR}/${IMG_LABEL}.raw.gz"
	log "Converting ${IN_QCOW2} to compressed raw image (${RAW_GZ}) for Linode"
	qemu-img convert -f qcow2 -O raw "${IN_QCOW2}" /dev/stdout | gzip -c > "${RAW_GZ}" \
		|| die "Failed to convert QCOW2 to raw.gz"

	REQ_BODY="$(jq -n --arg label "${IMG_LABEL}" --arg region "${IMG_REGION}" \
		'{label: $label, region: $region, description: "Wintersys ADT Golden Image", cloud_init: true}')"

	RESP_JSON="$(curl -fsSL -X POST -H "${AUTH_HDR}" -H "Content-Type: application/json" \
		-d "${REQ_BODY}" "${UPLOAD_ENDPOINT}")" || die "Failed to initiate Linode image upload"

	UPLOAD_URL="$("${PRINTF:-printf}" '%s' "${RESP_JSON}" | jq -r '.upload_to')"
	IMAGE_ID="$("${PRINTF:-printf}" '%s' "${RESP_JSON}" | jq -r '.image.id')"
	[ -n "${UPLOAD_URL}" ] && [ "${UPLOAD_URL}" != "null" ] || die "Missing upload_to URL in Linode response"
	[ -n "${IMAGE_ID}" ] && [ "${IMAGE_ID}" != "null" ] || die "Missing image.id in Linode response"

	log "Uploading ${RAW_GZ} to Linode Image Storage (${IMG_REGION})"
	curl -fsSL -X PUT -H "Content-Type: application/octet-stream" \
		--upload-file "${RAW_GZ}" "${UPLOAD_URL}" >/dev/null \
		|| die "Failed to upload image binary to Linode"

	"${RM:-rm}" -f "${RAW_GZ}"
	"${PRINTF:-printf}" '%s\n' "${IMAGE_ID}"
}
