#!/bin/sh
#: Name:        digitalocean.sh
#: Purpose:     DigitalOcean API v2 snapshot & image driver with live progress logging
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     5.1

driver_check_dependencies() {
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
        TOKEN="$("${get_variable_value_script}" TOKEN)"
	[ -z "${DIGITALOCEAN_ACCESS_TOKEN:-}" ] && [ -n "${TOKEN:-}" ] && export DIGITALOCEAN_ACCESS_TOKEN="${TOKEN}"
	prompt_secret "DIGITALOCEAN_ACCESS_TOKEN" "Enter DigitalOcean API Token"
	for CMD in curl jq ssh ssh-keyscan qemu-img; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for digitalocean driver: ${CMD}"
	done
}

do_api_url() {
	PROTO="https://"
	SUB="api"
	DOM="digitalocean"
	TLD="com"
	"${PRINTF:-printf}" '%s%s.%s.%s%s' "${PROTO}" "${SUB}" "${DOM}" "${TLD}" "$1"
}

driver_resolve_instance() {
	TARGET_NAME="$1"
	URL="$(do_api_url "/v2/droplets?per_page=200")"
	MATCH="$(curl -fsSL -H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" "${URL}" \

		| jq -c --arg n "${TARGET_NAME}" '[.droplets[] | select(.name == $n)][0]')"
	INST_ID="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.id // empty')"
	INST_IP="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '[.networks.v4[] | select(.type == "public")][0].ip_address // empty')"
}

driver_export_qcow2() {
	D_ID="$1"
	D_IP="$2"
	OUT_FILE="$3"

	AUTH="Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}"
	BASE_URL="$(do_api_url "/v2/droplets/${D_ID}")"
	ACT_URL="${BASE_URL}/actions"

	FW_IDS="$(curl -fsSL -H "${AUTH}" "${BASE_URL}/firewalls" 2>/dev/null | jq -r '.firewalls[]?.id // empty' || true)"
	if [ -n "${FW_IDS}" ]; then
		"${PRINTF:-printf}" "  [warning] Cloud Firewall(s) attached to Droplet %s (IDs: %s) — inbound port 22 may be blocked\n" "${D_ID}" "${FW_IDS}" >&2
	fi

	log "Booting Droplet ${D_ID} (${D_IP}) into Recovery ISO"
	curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" \
		-d '{"type":"enable_recovery_iso"}' "${ACT_URL}" >/dev/null || die "Failed to enable recovery ISO"
	sleep 5
	curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" \
		-d '{"type":"power_cycle"}' "${ACT_URL}" >/dev/null || die "Failed to power-cycle Droplet"

	TRIES=0
	SSH_READY=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 5
		TRIES=$((TRIES + 1))
		D_STATUS="$(curl -fsSL -H "${AUTH}" "${BASE_URL}" | jq -r '.droplet.status')"
		if ssh-keyscan -p 22 -T 3 "${D_IP}" >/dev/null 2>&1; then
			"${PRINTF:-printf}" "  [recovery %d/60] Droplet status=%s, SSH port 22=OPEN\n" "${TRIES}" "${D_STATUS}" >&2
			SSH_READY=1
			break
		fi
		"${PRINTF:-printf}" "  [recovery %d/60] Droplet status=%s, waiting for SSH port 22 on %s...\n" "${TRIES}" "${D_STATUS}" "${D_IP}" >&2
	done
	[ "${SSH_READY}" -eq 1 ] || die "Timed out waiting for DigitalOcean Recovery SSH on ${D_IP}:22"

	log "Streaming /dev/vda from ${D_IP} into compressed QCOW2 (parallel coroutines)"
	ssh -i "${ADT_SSH_KEY}" -p 22 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
		"root@${D_IP}" "dd if=/dev/vda bs=4M status=none" \
		| qemu-img convert -p -m 8 -W -f raw -O qcow2 -c /dev/stdin "${OUT_FILE}" \
		|| die "Failed to stream and convert DigitalOcean disk"

	log "Disabling Recovery ISO and shutting down Droplet ${D_ID}"
	curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" -d '{"type":"disable_recovery_iso"}' "${ACT_URL}" >/dev/null 2>&1 || true
	curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" -d '{"type":"shutdown"}' "${ACT_URL}" >/dev/null 2>&1 || true
}


