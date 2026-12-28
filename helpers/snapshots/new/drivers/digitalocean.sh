#!/bin/sh
#: Name:        digitalocean.sh
#: Purpose:     DigitalOcean API v2 snapshot & image driver
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     4.1

driver_check_dependencies() {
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
	ACT_URL="$(do_api_url "/v2/droplets/${D_ID}/actions")"

	log "Booting Droplet ${D_ID} (${D_IP}) into Recovery ISO"
	curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" \
		-d '{"type":"enable_recovery_iso"}' "${ACT_URL}" >/dev/null || die "Failed to enable recovery ISO"
	sleep 5
	curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" \
		-d '{"type":"power_cycle"}' "${ACT_URL}" >/dev/null || die "Failed to power-cycle Droplet"

	TRIES=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 5
		TRIES=$((TRIES + 1))
		if ssh-keyscan -p 22 -T 3 "${D_IP}" >/dev/null 2>&1; then
			break
		fi
	done
	[ "${TRIES}" -lt 60 ] || die "Timed out waiting for DigitalOcean Recovery SSH on ${D_IP}"

	log "Streaming /dev/vda from ${D_IP} into compressed QCOW2 (parallel coroutines)"
	ssh -i "${ADT_SSH_KEY}" -p 22 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
		"root@${D_IP}" "dd if=/dev/vda bs=4M status=none" \
		| qemu-img convert -m 8 -W -f raw -O qcow2 -c /dev/stdin "${OUT_FILE}" \
		|| die "Failed to stream and convert DigitalOcean disk"

	curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" -d '{"type":"disable_recovery_iso"}' "${ACT_URL}" >/dev/null 2>&1 || true
	curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" -d '{"type":"shutdown"}' "${ACT_URL}" >/dev/null 2>&1 || true
}

