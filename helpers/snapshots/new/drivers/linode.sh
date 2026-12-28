#!/bin/sh
#: Name:        linode.sh
#: Purpose:     Linode API v4 snapshot & image driver with live step-by-step progress output
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     5.1

driver_check_dependencies() {
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
        TOKEN="$("${get_variable_value_script}" TOKEN)"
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
	TARGET_DISK_MB="${LINODE_SHRINK_DISK_MB:-10240}"

	AUTH="Authorization: Bearer ${LINODE_TOKEN}"
	BASE_URL="$(linode_api_url "/v4/linode/instances/${L_ID}")"

	DISK_JSON="$(curl -fsSL -H "${AUTH}" "${BASE_URL}/disks" \

		| jq -c '[.data[] | select(.filesystem != "swap")][0]')"
	DISK_ID="$("${PRINTF:-printf}" '%s' "${DISK_JSON}" | jq -r '.id // empty')"
	DISK_SIZE="$("${PRINTF:-printf}" '%s' "${DISK_JSON}" | jq -r '.size // 0')"
	[ -n "${DISK_ID}" ] && [ "${DISK_ID}" != "null" ] || die "Unable to find root disk ID for Linode ${L_ID}"

	# 1. Shut down instance cleanly with live status
	TRIES=0
	while [ "${TRIES}" -lt 30 ]; do
		STATUS="$(curl -fsSL -H "${AUTH}" "${BASE_URL}" | jq -r '.status')"
		"${PRINTF:-printf}" "  [shutdown %d/30] Linode %s status: %s\n" "$((TRIES + 1))" "${L_ID}" "${STATUS}" >&2
		[ "${STATUS}" = "offline" ] && break
		[ "${TRIES}" -eq 0 ] && curl -fsSL -X POST -H "${AUTH}" "${BASE_URL}/shutdown" >/dev/null 2>&1 || true
		sleep 4
		TRIES=$((TRIES + 1))
	done
	[ "${STATUS}" = "offline" ] || die "Timed out waiting for Linode ${L_ID} to reach offline status"

	# 2. Shrink oversized root disk with live status
	if [ "${DISK_SIZE}" -gt "${TARGET_DISK_MB}" ] 2>/dev/null; then
		log "Shrinking Linode root disk ${DISK_ID} from ${DISK_SIZE} MB to ${TARGET_DISK_MB} MB"
		curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" \
			-d "{\"size\":${TARGET_DISK_MB}}" \
			"${BASE_URL}/disks/${DISK_ID}/resize" >/dev/null || die "Failed to initiate Linode disk shrink"

		TRIES=0
		while [ "${TRIES}" -lt 60 ]; do
			sleep 5
			TRIES=$((TRIES + 1))
			D_STATUS="$(curl -fsSL -H "${AUTH}" "${BASE_URL}/disks/${DISK_ID}" | jq -r '.status')"
			"${PRINTF:-printf}" "  [resize %d/60] Disk %s status: %s\n" "${TRIES}" "${DISK_ID}" "${D_STATUS}" >&2
			[ "${D_STATUS}" = "ready" ] && break
		done
		[ "${TRIES}" -lt 60 ] || die "Timed out waiting for Linode disk ${DISK_ID} shrink"
	fi

	# 3. Check for attached Cloud Firewalls that could block Rescue SSH port 22
	FW_IDS="$(curl -fsSL -H "${AUTH}" "${BASE_URL}/firewalls" 2>/dev/null | jq -r '.data[]?.id // empty' || true)"
	if [ -n "${FW_IDS}" ]; then
		"${PRINTF:-printf}" "  [warning] Cloud Firewall(s) attached to Linode %s (IDs: %s) — inbound port 22 may be blocked\n" "${L_ID}" "${FW_IDS}" >&2
	fi

	# 4. Boot Rescue Mode and print live instance + SSH port 22 status every 5s
	log "Booting Linode ${L_ID} (${L_IP}) into Rescue Mode (disk ${DISK_ID} -> /dev/sda)"
	curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" \
		-d "{\"devices\":{\"sda\":{\"disk_id\":${DISK_ID}}}}" \
		"${BASE_URL}/rescue" >/dev/null || die "Failed to boot Linode ${L_ID} into Rescue Mode"

	TRIES=0
	SSH_READY=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 5
		TRIES=$((TRIES + 1))
		L_STATUS="$(curl -fsSL -H "${AUTH}" "${BASE_URL}" | jq -r '.status')"
		if ssh-keyscan -p 22 -T 3 "${L_IP}" >/dev/null 2>&1; then
			"${PRINTF:-printf}" "  [rescue %d/60] Linode status=%s, SSH port 22=OPEN\n" "${TRIES}" "${L_STATUS}" >&2
			SSH_READY=1
			break
		fi
		"${PRINTF:-printf}" "  [rescue %d/60] Linode status=%s, waiting for SSH port 22 on %s...\n" "${TRIES}" "${L_STATUS}" "${L_IP}" >&2
	done
	[ "${SSH_READY}" -eq 1 ] || die "Timed out waiting for Linode Rescue SSH on ${L_IP}:22 (check Cloud Firewall or Rescue SSH daemon)"

	# 5. Stream /dev/sda with live qemu-img percentage progress (-p)
	log "Streaming /dev/sda from ${L_IP} into compressed QCOW2 (parallel coroutines)"
	ssh -i "${ADT_SSH_KEY}" -p 22 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
		"root@${L_IP}" "dd if=/dev/sda bs=4M status=none" \
		| qemu-img convert -p -m 8 -W -f raw -O qcow2 -c /dev/stdin "${OUT_FILE}" \
		|| die "Failed to stream and convert Linode disk"

	log "Shutting down Linode ${L_ID} after capture"
	curl -fsSL -X POST -H "${AUTH}" "${BASE_URL}/shutdown" >/dev/null 2>&1 || true
}



