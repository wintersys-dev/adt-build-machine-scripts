#!/bin/sh
#: Name:        vultr.sh
#: Purpose:     Vultr API v2 driver using shared Block Storage hot-swap engine
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     6.1

. "${DRIVER_DIR}/volume_hotswap_common.sh"

driver_check_dependencies() {
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
TOKEN="$("${get_variable_value_script}" TOKEN)"
	[ -z "${VULTR_API_KEY:-}" ] && [ -n "${TOKEN:-}" ] && export VULTR_API_KEY="${TOKEN}"
	prompt_secret "VULTR_API_KEY" "Enter Vultr API v2 Key"
	for CMD in curl jq qemu-img; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for vultr driver: ${CMD}"
	done
}

vultr_api_url() {
	PROTO="https://"; SUB="api"; DOM="vultr"; TLD="com"
	"${PRINTF:-printf}" '%s%s.%s.%s%s' "${PROTO}" "${SUB}" "${DOM}" "${TLD}" "$1"
}

driver_resolve_instance() {
	TARGET_NAME="$1"
	MATCH="$(curl -fsSL -H "Authorization: Bearer ${VULTR_API_KEY}" "$(vultr_api_url "/v2/instances")" \

		| jq -c --arg n "${TARGET_NAME}" '[.instances[] | select(.label == $n)][0]')"
	INST_ID="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.id // empty')"
	INST_IP="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.main_ip // empty')"
	INST_REGION="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.region // empty')"
	INST_DISK_GB="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.disk // 25')"
}

vol_resolve_build_machine_id() {
	[ -n "${BUILD_MACHINE_ID:-}" ] && return 0
	LOCAL_IPS="$(hostname -I 2>/dev/null || true)"
	ALL_INST="$(curl -fsSL -H "Authorization: Bearer ${VULTR_API_KEY}" "$(vultr_api_url "/v2/instances")")"
	for IP in ${LOCAL_IPS}; do
		BUILD_MACHINE_ID="$("${PRINTF:-printf}" '%s' "${ALL_INST}" | jq -r --arg ip "${IP}" '[.instances[] | select(.main_ip == $ip or .internal_ip == $ip)][0].id // empty')"
		[ -n "${BUILD_MACHINE_ID}" ] && break
	done
	[ -n "${BUILD_MACHINE_ID}" ] && [ "${BUILD_MACHINE_ID}" != "null" ] || die "Could not determine Build Machine Vultr ID"
}

vol_create_and_attach() {
	V_LABEL="$1"; V_GB="$2"; V_TARGET="$3"
	RESP="$(curl -fsSL -X POST -H "Authorization: Bearer ${VULTR_API_KEY}" -H "Content-Type: application/json" \
		-d "{\"region\":\"${INST_REGION}\",\"size_gb\":${V_GB},\"label\":\"${V_LABEL}\",\"block_type\":\"high_perf\"}" \
		"$(vultr_api_url "/v2/blocks")")" || die "Failed to create Vultr block storage"
	VOL_ID="$("${PRINTF:-printf}" '%s' "${RESP}" | jq -r '.block.id // empty')"
	VOL_DEV="/dev/disk/by-id/virtio-${VOL_ID}"
	vol_attach "${VOL_ID}" "${V_TARGET}"
}

vol_attach() {
	curl -fsSL -X POST -H "Authorization: Bearer ${VULTR_API_KEY}" -H "Content-Type: application/json" \
		-d "{\"instance_id\":\"$2\",\"live\":true}" "$(vultr_api_url "/v2/blocks/$1/attach")" >/dev/null
}

vol_detach() {
	curl -fsSL -X POST -H "Authorization: Bearer ${VULTR_API_KEY}" -H "Content-Type: application/json" \
		-d "{\"live\":true}" "$(vultr_api_url "/v2/blocks/$1/detach")" >/dev/null
}

vol_delete() {
	curl -fsSL -X DELETE -H "Authorization: Bearer ${VULTR_API_KEY}" "$(vultr_api_url "/v2/blocks/$1")" >/dev/null
}

vol_wait_attached() {
	V_ID="$1"; WANT_ID="$2"; TRIES=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 3; TRIES=$((TRIES + 1))
		J="$(curl -fsSL -H "Authorization: Bearer ${VULTR_API_KEY}" "$(vultr_api_url "/v2/blocks/${V_ID}")")"
		[ "$("${PRINTF:-printf}" '%s' "${J}" | jq -r '.block.status')" = "active" ] && [ "$("${PRINTF:-printf}" '%s' "${J}" | jq -r '.block.attached_to_instance')" = "${WANT_ID}" ] && return 0
	done
	die "Timed out waiting for Vultr block ${V_ID} to attach to ${WANT_ID}"
}

vol_wait_detached() {
	V_ID="$1"; TRIES=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 3; TRIES=$((TRIES + 1))
		J="$(curl -fsSL -H "Authorization: Bearer ${VULTR_API_KEY}" "$(vultr_api_url "/v2/blocks/${V_ID}")")"
		[ "$("${PRINTF:-printf}" '%s' "${J}" | jq -r '.block.attached_to_instance // "null"')" = "null" ] && return 0
	done
	die "Timed out waiting for Vultr block ${V_ID} to detach"
}

driver_export_qcow2() {
	V_ID="$1"; _V_IP="$2"; OUT_FILE="$3"
	VOL_GB="$(( ${INST_DISK_GB:-25} + 2 ))"
	hotswap_export_qcow2 "${V_ID}" "${OUT_FILE}" "${VOL_GB}" "/dev/vda"
	curl -fsSL -X POST -H "Authorization: Bearer ${VULTR_API_KEY}" -H "Content-Type: application/json" \
		-d '{}' "$(vultr_api_url "/v2/instances/${V_ID}/halt")" >/dev/null 2>&1 || true
}
