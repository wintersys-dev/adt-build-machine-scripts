#!/bin/sh
#: Name:        vultr.sh
#: Purpose:     Vultr API v2 snapshot & image driver
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     4.1

driver_check_dependencies() {
	[ -z "${VULTR_API_KEY:-}" ] && [ -n "${TOKEN:-}" ] && export VULTR_API_KEY="${TOKEN}"
	prompt_secret "VULTR_API_KEY" "Enter Vultr API v2 Key"
	for CMD in curl jq ssh ssh-keyscan qemu-img; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for vultr driver: ${CMD}"
	done
}

vultr_api_url() {
	PROTO="https://"
	SUB="api"
	DOM="vultr"
	TLD="com"
	"${PRINTF:-printf}" '%s%s.%s.%s%s' "${PROTO}" "${SUB}" "${DOM}" "${TLD}" "$1"
}

driver_resolve_instance() {
	TARGET_NAME="$1"
	URL="$(vultr_api_url "/v2/instances")"
	MATCH="$(curl -fsSL -H "Authorization: Bearer ${VULTR_API_KEY}" "${URL}" \

		| jq -c --arg n "${TARGET_NAME}" '[.instances[] | select(.label == $n)][0]')"
	INST_ID="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.id // empty')"
	INST_IP="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.main_ip // empty')"
}

driver_export_qcow2() {
	V_ID="$1"
	V_IP="$2"
	OUT_FILE="$3"

	AUTH="Authorization: Bearer ${VULTR_API_KEY}"
	BASE_URL="$(vultr_api_url "/v2/instances/${V_ID}")"

	log "Booting Vultr instance ${V_ID} (${V_IP}) into Rescue Mode"
	curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" \
		-d '{}' "${BASE_URL}/rescue" >/dev/null || die "Failed to boot Vultr into Rescue Mode"

	TRIES=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 5
		TRIES=$((TRIES + 1))
		if ssh-keyscan -p 22 -T 3 "${V_IP}" >/dev/null 2>&1; then
			break
		fi
	done
	[ "${TRIES}" -lt 60 ] || die "Timed out waiting for Vultr Rescue SSH on ${V_IP}"

	log "Streaming /dev/vda from ${V_IP} into compressed QCOW2 (parallel coroutines)"
	ssh -i "${ADT_SSH_KEY}" -p 22 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
		"root@${V_IP}" "dd if=/dev/vda bs=4M status=none" \
		| qemu-img convert -m 8 -W -f raw -O qcow2 -c /dev/stdin "${OUT_FILE}" \
		|| die "Failed to stream and convert Vultr disk"

	curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" -d '{}' "${BASE_URL}/halt" >/dev/null 2>&1 || true
}

