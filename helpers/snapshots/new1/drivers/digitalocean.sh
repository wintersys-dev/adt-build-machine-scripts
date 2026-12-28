#!/bin/sh
#: Name:        digitalocean.sh
#: Purpose:     DigitalOcean API v2 driver using shared Block Storage hot-swap engine
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     6.1

. "${DRIVER_DIR}/volume_hotswap_common.sh"

driver_check_dependencies() {
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
TOKEN="$("${get_variable_value_script}" TOKEN)"
	[ -z "${DIGITALOCEAN_ACCESS_TOKEN:-}" ] && [ -n "${TOKEN:-}" ] && export DIGITALOCEAN_ACCESS_TOKEN="${TOKEN}"
	prompt_secret "DIGITALOCEAN_ACCESS_TOKEN" "Enter DigitalOcean API Token"
	for CMD in curl jq qemu-img; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for digitalocean driver: ${CMD}"
	done
}

do_api_url() {
	PROTO="https://"; SUB="api"; DOM="digitalocean"; TLD="com"
	"${PRINTF:-printf}" '%s%s.%s.%s%s' "${PROTO}" "${SUB}" "${DOM}" "${TLD}" "$1"
}

driver_resolve_instance() {
	TARGET_NAME="$1"
	MATCH="$(curl -fsSL -H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" "$(do_api_url "/v2/droplets?per_page=200")" \

		| jq -c --arg n "${TARGET_NAME}" '[.droplets[] | select(.name == $n)][0]')"
	INST_ID="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.id // empty')"
	INST_IP="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '[.networks.v4[] | select(.type == "public")][0].ip_address // empty')"
	INST_REGION="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.region.slug // empty')"
	INST_DISK_GB="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.disk // 25')"
}

vol_resolve_build_machine_id() {
	[ -n "${BUILD_MACHINE_ID:-}" ] && return 0
	LOCAL_IPS="$(hostname -I 2>/dev/null || true)"
	ALL_DROPLETS="$(curl -fsSL -H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" "$(do_api_url "/v2/droplets?per_page=200")")"
	for IP in ${LOCAL_IPS}; do
		BUILD_MACHINE_ID="$("${PRINTF:-printf}" '%s' "${ALL_DROPLETS}" | jq -r --arg ip "${IP}" '[.droplets[] | select(.networks.v4[].ip_address == $ip)][0].id // empty')"
		[ -n "${BUILD_MACHINE_ID}" ] && break
	done
	[ -n "${BUILD_MACHINE_ID}" ] && [ "${BUILD_MACHINE_ID}" != "null" ] || die "Could not determine Build Machine Droplet ID"
}

vol_create_and_attach() {
	V_LABEL="$1"; V_GB="$2"; V_TARGET="$3"
	RESP="$(curl -fsSL -X POST -H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" -H "Content-Type: application/json" \
		-d "{\"size_gigabytes\":${V_GB},\"name\":\"${V_LABEL}\",\"region\":\"${INST_REGION}\",\"filesystem_type\":\"\"}" \
		"$(do_api_url "/v2/volumes")")" || die "Failed to create DigitalOcean volume"
	VOL_ID="$("${PRINTF:-printf}" '%s' "${RESP}" | jq -r '.volume.id // empty')"
	VOL_DEV="/dev/disk/by-id/scsi-0DO_Volume_${V_LABEL}"
	vol_attach "${VOL_ID}" "${V_TARGET}"
}

vol_attach() {
	curl -fsSL -X POST -H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" -H "Content-Type: application/json" \
		-d "{\"type\":\"attach\",\"droplet_id\":$2}" "$(do_api_url "/v2/volumes/$1/actions")" >/dev/null
}

vol_detach() {
	curl -fsSL -X POST -H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" -H "Content-Type: application/json" \
		-d "{\"type\":\"detach\",\"droplet_id\":$2}" "$(do_api_url "/v2/volumes/$1/actions")" >/dev/null
}

vol_delete() {
	curl -fsSL -X DELETE -H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" "$(do_api_url "/v2/volumes/$1")" >/dev/null
}

vol_wait_attached() {
	V_ID="$1"; WANT_ID="$2"; TRIES=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 3; TRIES=$((TRIES + 1))
		ATTACHED="$("${PRINTF:-printf}" '%s' "$(curl -fsSL -H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" "$(do_api_url "/v2/volumes/${V_ID}")")" | jq -r '.volume.droplet_ids[0] // "null"')"
		[ "${ATTACHED}" = "${WANT_ID}" ] && return 0
	done
	die "Timed out waiting for DigitalOcean volume ${V_ID} to attach to ${WANT_ID}"
}

vol_wait_detached() {
	V_ID="$1"; TRIES=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 3; TRIES=$((TRIES + 1))
		CNT="$("${PRINTF:-printf}" '%s' "$(curl -fsSL -H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" "$(do_api_url "/v2/volumes/${V_ID}")")" | jq -r '.volume.droplet_ids | length')"
		[ "${CNT}" -eq 0 ] && return 0
	done
	die "Timed out waiting for DigitalOcean volume ${V_ID} to detach"
}

driver_export_qcow2() {
	D_ID="$1"; _D_IP="$2"; OUT_FILE="$3"
	VOL_GB="$(( ${INST_DISK_GB:-25} + 2 ))"
	hotswap_export_qcow2 "${D_ID}" "${OUT_FILE}" "${VOL_GB}" "/dev/vda"
	curl -fsSL -X POST -H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" -H "Content-Type: application/json" \
		-d '{"type":"shutdown"}' "$(do_api_url "/v2/droplets/${D_ID}/actions")" >/dev/null 2>&1 || true
}
