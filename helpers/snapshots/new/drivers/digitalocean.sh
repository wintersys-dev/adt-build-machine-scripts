#!/bin/sh
#: Name:        digitalocean.sh
#: Purpose:     DigitalOcean driver for TransferSnapshot.sh (Rescue stream export & Custom Image import)
#: Author:      Peter Winter
#: Date:        27/12/2026
#: Version:     1.0

driver_check_dependencies() {
	for CMD in doctl aws curl jq ssh ssh-keyscan qemu-img; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for digitalocean driver: ${CMD}"
	done
}

driver_export_qcow2() {
	DROPLET_ID="$1"
	OUT_QCOW2="$2"

	DROPLET_IP="$(doctl compute droplet get "${DROPLET_ID}" --format PublicIPv4 --no-header | tr -d '[:space:]')"
	[ -n "${DROPLET_IP}" ] || die "Unable to resolve PublicIPv4 for Droplet ${DROPLET_ID}"

	log "Booting Droplet ${DROPLET_ID} into Recovery ISO"
	doctl compute droplet-action enable-recovery-iso "${DROPLET_ID}" --wait >/dev/null \
		|| die "Failed to enable DigitalOcean recovery ISO"
	doctl compute droplet-action power-cycle "${DROPLET_ID}" --wait >/dev/null \
		|| die "Failed to power-cycle Droplet ${DROPLET_ID}"

	TRIES=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 5
		TRIES=$((TRIES + 1))
		if ssh-keyscan -T 3 "${DROPLET_IP}" >/dev/null 2>&1; then
			break
		fi
	done
	[ "${TRIES}" -lt 60 ] || die "Timed out waiting for DigitalOcean Recovery SSH on ${DROPLET_IP}"

	log "Streaming /dev/vda from ${DROPLET_IP} to ${OUT_QCOW2}"
	ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
		"root@${DROPLET_IP}" "dd if=/dev/vda bs=4M status=none" \
		| qemu-img convert -f raw -O qcow2 -c /dev/stdin "${OUT_QCOW2}" \
		|| die "Failed to stream and convert DigitalOcean disk"

	doctl compute droplet-action disable-recovery-iso "${DROPLET_ID}" >/dev/null 2>&1 || true
	doctl compute droplet-action shutdown "${DROPLET_ID}" >/dev/null 2>&1 || true
}

driver_import_qcow2() {
	IN_QCOW2="$1"
	_SHA256="$2"
	IMG_NAME="$3"
	DO_REGION="${4:-lon1}"
	SPACES_BUCKET="${5:-wintersys-snapshots}"

	SPACES_REG="${SPACES_REGION:-${DO_REGION}}"
	PROTO="https://"
	SPACES_EP="${PROTO}${SPACES_REG}.digitaloceanspaces.com"
	OBJ_KEY="${IMG_NAME}.qcow2"

	log "Staging ${OBJ_KEY} to DigitalOcean Spaces (${SPACES_BUCKET} in ${SPACES_REG})"
	aws --endpoint-url "${SPACES_EP}" s3 mb "s3://${SPACES_BUCKET}" >/dev/null 2>&1 || true
	aws --endpoint-url "${SPACES_EP}" s3 cp "${IN_QCOW2}" "s3://${SPACES_BUCKET}/${OBJ_KEY}" --acl public-read >/dev/null \
		|| die "Failed to upload QCOW2 to DigitalOcean Spaces"

	IMG_URL="${PROTO}${SPACES_BUCKET}.${SPACES_REG}about:sanitized{OBJ_KEY}"

	log "Importing Custom Image '${IMG_NAME}' into DigitalOcean (${DO_REGION})"
	IMG_ID="$(doctl compute image create "${IMG_NAME}" \
		--image-url "${IMG_URL}" \
		--region "${DO_REGION}" \
		--image-distribution "Debian" \
		--wait \
		--format ID \
		--no-header | tr -d '[:space:]')" || die "DigitalOcean custom image import failed"

	aws --endpoint-url "${SPACES_EP}" s3 rm "s3://${SPACES_BUCKET}/${OBJ_KEY}" >/dev/null 2>&1 || true
	"${PRINTF:-printf}" '%s\n' "${IMG_ID}"
}

