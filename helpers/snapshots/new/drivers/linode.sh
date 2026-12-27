#!/bin/sh
#: Name:        linode.sh
#: Purpose:     Linode API v4 driver for TransferSnapshot.sh (Rescue disk export & Image Upload import)
#: Author:      Peter Winter
#: Date:        27/12/2026
#: Version:     1.0

driver_check_dependencies() {
	[ -n "${LINODE_TOKEN:-}" ] || die "LINODE_TOKEN environment variable must be set"
	for CMD in curl jq ssh ssh-keyscan qemu-img gzip; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for linode driver: ${CMD}"
	done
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
	[ -n "${UPLOAD_URL}" ] && [ "${UPLOAD_URL}" != "null" ] || die "Missing upload_to URL in Linode response"

	log "Uploading ${RAW_GZ} to Linode Image Storage (${IMG_REGION})"
	curl -fsSL -X PUT -H "Content-Type: application/octet-stream" \
		--upload-file "${RAW_GZ}" "${UPLOAD_URL}" >/dev/null \
		|| die "Failed to upload image binary to Linode"

	"${RM:-rm}" -f "${RAW_GZ}"
}
