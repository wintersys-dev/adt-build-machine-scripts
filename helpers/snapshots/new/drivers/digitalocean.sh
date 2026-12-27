#!/bin/sh
#: Name:        digitalocean.sh
#: Purpose:     CLI-free DigitalOcean API v2 + Spaces SigV4 driver for TransferSnapshot.sh
#: Author:      Peter Winter
#: Date:        27/12/2026
#: Version:     2.0

. "${SCRIPT_DIR}/s3_sigv4.sh"

driver_check_dependencies() {
	[ -n "${DIGITALOCEAN_ACCESS_TOKEN:-}" ] || die "DIGITALOCEAN_ACCESS_TOKEN must be set"
	for CMD in curl jq openssl ssh ssh-keyscan qemu-img; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for digitalocean driver: ${CMD}"
	done
}

do_api_call() {
	METHOD="$1"
	API_PATH="$2"
	BODY="${3:-}"

	PROTO="https://"
	HOST="https://digitalocean.com"
	AUTH_HDR="Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}"

	if [ -n "${BODY}" ]; then
		curl -fsSL -X "${METHOD}" -H "${AUTH_HDR}" -H "Content-Type: application/json" \
			-d "${BODY}" "${PROTO}${HOST}${API_PATH}"
	else
		curl -fsSL -X "${METHOD}" -H "${AUTH_HDR}" "${PROTO}${HOST}${API_PATH}"
	fi
}

driver_export_qcow2() {
	DROPLET_ID="$1"
	OUT_QCOW2="$2"

	DROPLET_IP="$(do_api_call GET "/v2/droplets/${DROPLET_ID}" \

		| jq -r '[.droplet.networks.v4[] | select(.type == "public")][0].ip_address')"
	[ -n "${DROPLET_IP}" ] && [ "${DROPLET_IP}" != "null" ] || die "Unable to resolve public IPv4 for Droplet ${DROPLET_ID}"

	log "Booting Droplet ${DROPLET_ID} into Recovery ISO"
	do_api_call POST "/v2/droplets/${DROPLET_ID}/actions" '{"type":"enable_recovery_iso"}' >/dev/null \
		|| die "Failed to enable DigitalOcean recovery ISO"
	sleep 5
	do_api_call POST "/v2/droplets/${DROPLET_ID}/actions" '{"type":"power_cycle"}' >/dev/null \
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

	do_api_call POST "/v2/droplets/${DROPLET_ID}/actions" '{"type":"disable_recovery_iso"}' >/dev/null 2>&1 || true
	do_api_call POST "/v2/droplets/${DROPLET_ID}/actions" '{"type":"shutdown"}' >/dev/null 2>&1 || true
}

driver_import_qcow2() {
	IN_QCOW2="$1"
	_SHA256="$2"
	IMG_NAME="$3"
	DO_REGION="${4:-lon1}"
	SPACES_BUCKET="${5:-wintersys-snapshots}"

	[ -n "${SPACES_ACCESS_KEY:-}" ] && [ -n "${SPACES_SECRET_KEY:-}" ] \
		|| die "SPACES_ACCESS_KEY and SPACES_SECRET_KEY must be set for DigitalOcean import"

	SPACES_REG="${SPACES_REGION:-${DO_REGION}}"
	SPACES_HOST="${SPACES_BUCKET}.${SPACES_REG}.digitaloceanspaces.com"
	OBJ_URI="/${IMG_NAME}.qcow2"

	log "Staging ${IMG_NAME}.qcow2 to DigitalOcean Spaces (${SPACES_HOST})"
	s3_sigv4_request PUT "${SPACES_HOST}" "${OBJ_URI}" "${SPACES_REG}" \
		"${SPACES_ACCESS_KEY}" "${SPACES_SECRET_KEY}" "${IN_QCOW2}" "public-read" \
		|| die "Failed to upload QCOW2 to DigitalOcean Spaces"

	PROTO="https://"
	IMG_URL="${PROTO}${SPACES_HOST}${OBJ_URI}"
	REQ_BODY="$(jq -n --arg name "${IMG_NAME}" --arg url "${IMG_URL}" --arg region "${DO_REGION}" \
		'{name: $name, url: $url, distribution: "Debian", region: $region, description: "Wintersys ADT Golden Image"}')"

	log "Importing Custom Image '${IMG_NAME}' into DigitalOcean (${DO_REGION})"
	RESP_JSON="$(do_api_call POST "/v2/images" "${REQ_BODY}")" || die "DigitalOcean custom image import failed"
	IMG_ID="$("${PRINTF:-printf}" '%s' "${RESP_JSON}" | jq -r '.image.id')"
	[ -n "${IMG_ID}" ] && [ "${IMG_ID}" != "null" ] || die "Missing image.id in DigitalOcean response"

	TRIES=0
	while [ "${TRIES}" -lt 120 ]; do
		sleep 10
		TRIES=$((TRIES + 1))
		STATUS="$(do_api_call GET "/v2/images/${IMG_ID}" | jq -r '.image.status')"
		[ "${STATUS}" = "available" ] && break
		[ "${STATUS}" = "deleted" ] && die "DigitalOcean image import failed"
	done

	s3_sigv4_request DELETE "${SPACES_HOST}" "${OBJ_URI}" "${SPACES_REG}" \
		"${SPACES_ACCESS_KEY}" "${SPACES_SECRET_KEY}"

	"${PRINTF:-printf}" '%s\n' "${IMG_ID}"
}


