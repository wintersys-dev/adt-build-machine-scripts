#!/bin/sh
#: Name:        vultr.sh
#: Purpose:     Vultr API v2 snapshot & image driver with live progress logging
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     5.1

driver_check_dependencies() {
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
        TOKEN="$("${get_variable_value_script}" TOKEN)"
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

	FW_GROUP="$(curl -fsSL -H "${AUTH}" "${BASE_URL}" 2>/dev/null | jq -r '.instance.firewall_group_id // empty' || true)"
	if [ -n "${FW_GROUP}" ] && [ "${FW_GROUP}" != "null" ]; then
		"${PRINTF:-printf}" "  [warning] Firewall Group (%s) attached to Vultr instance %s — inbound port 22 may be blocked\n" "${FW_GROUP}" "${V_ID}" >&2
	fi

	log "Booting Vultr instance ${V_ID} (${V_IP}) into Rescue Mode"
	curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" \
		-d '{}' "${BASE_URL}/rescue" >/dev/null || die "Failed to boot Vultr into Rescue Mode"

	TRIES=0
	SSH_READY=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 5
		TRIES=$((TRIES + 1))
		V_STATUS="$(curl -fsSL -H "${AUTH}" "${BASE_URL}" | jq -r '.instance.power_status')"
		if ssh-keyscan -p 22 -T 3 "${V_IP}" >/dev/null 2>&1; then
			"${PRINTF:-printf}" "  [rescue %d/60] Vultr power_status=%s, SSH port 22=OPEN\n" "${TRIES}" "${V_STATUS}" >&2
			SSH_READY=1
			break
		fi
		"${PRINTF:-printf}" "  [rescue %d/60] Vultr power_status=%s, waiting for SSH port 22 on %s...\n" "${TRIES}" "${V_STATUS}" "${V_IP}" >&2
	done
	[ "${SSH_READY}" -eq 1 ] || die "Timed out waiting for Vultr Rescue SSH on ${V_IP}:22"

	log "Streaming /dev/vda from ${V_IP} into compressed QCOW2 (parallel coroutines)"
	ssh -i "${ADT_SSH_KEY}" -p 22 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
		"root@${V_IP}" "dd if=/dev/vda bs=4M status=none" \
		| qemu-img convert -p -m 8 -W -f raw -O qcow2 -c /dev/stdin "${OUT_FILE}" \
		|| die "Failed to stream and convert Vultr disk"

	log "Halting Vultr instance ${V_ID} after capture"
	curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" -d '{}' "${BASE_URL}/halt" >/dev/null 2>&1 || true
}


