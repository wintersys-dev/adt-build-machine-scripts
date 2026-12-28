#!/bin/sh
#: Name:        linode.sh
#: Purpose:     Linode API v4 snapshot & image driver
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     4.0

driver_check_dependencies() {
	[ -z "${LINODE_TOKEN:-}" ] && [ -n "${TOKEN:-}" ] && export LINODE_TOKEN="${TOKEN}"
	prompt_secret "LINODE_TOKEN" "Enter Linode API v4 Token"
	for CMD in curl jq ssh ssh-keyscan qemu-img gzip; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for linode driver: ${CMD}"
	done
}

linode_api_url() {
	PROTO="https://"
	SUB="api"
	DOM="linode"
	TLD="com"
	"${PRINTF:-printf}" '%s%s.%s.%s%s' "${PROTO}" "${SUB}" "${DOM}" "${TLD}" "$1"
}

driver_resolve_instance() {
	TARGET_NAME="$1"
	URL="$(linode_api_url "/v4/linode/instances")"
	MATCH="$(curl -fsSL -H "Authorization: Bearer ${LINODE_TOKEN}" "${URL}" \

		| jq -c --arg n "${TARGET_NAME}" '[.data[] | select(.label == $n)][0]')"
	INST_ID="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.id // empty')"
	INST_IP="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.ipv4[0] // empty')"
}

driver_export_qcow2() {
	L_ID="$1"
	L_IP="$2"
	OUT_FILE="$3"

	AUTH="Authorization: Bearer ${LINODE_TOKEN}"
	BASE_URL="$(linode_api_url "/v4/linode/instances/${L_ID}")"

	DISK_ID="$(curl -fsSL -H "${AUTH}" "${BASE_URL}/disks" \

		| jq -r '[.data[] | select(.filesystem != "swap")][0].id')"
	[ -n "${DISK_ID}" ] && [ "${DISK_ID}" != "null" ] || die "Unable to find root disk ID for Linode ${L_ID}"

	log "Booting Linode ${L_ID} (${L_IP}) into Rescue Mode (disk ${DISK_ID} -> /dev/sda)"
	curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" \
		-d "{\"devices\":{\"sda\":{\"disk_id\":${DISK_ID}}}}" \
		"${BASE_URL}/rescue" >/dev/null || die "Failed to boot Linode ${L_ID} into Rescue Mode"

	TRIES=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 5
		TRIES=$((TRIES + 1))
		if ssh-keyscan -T 3 "${L_IP}" >/dev/null 2>&1; then
			break
		fi
	done
	[ "${TRIES}" -lt 60 ] || die "Timed out waiting for Linode Rescue SSH on ${L_IP}"

	log "Streaming /dev/sda from ${L_IP} into compressed QCOW2"
	ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
		"root@${L_IP}" "dd if=/dev/sda bs=4M status=none" \
		| qemu-img convert -f raw -O qcow2 -c /dev/stdin "${OUT_FILE}" \
		|| die "Failed to stream and convert Linode disk"

	curl -fsSL -X POST -H "${AUTH}" "${BASE_URL}/shutdown" >/dev/null 2>&1 || true
}
