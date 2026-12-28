#!/bin/sh
#: Name:        vultr.sh
#: Purpose:     Vultr API v2 driver using shared Block Storage hot-swap engine
#:              (browser-safe URL construction, GetVariableValue TOKEN lookup & full HTTP error output)
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     6.3

. "${DRIVER_DIR}/volume_hotswap_common.sh"

driver_check_dependencies() {
	BUILD_HOME="$(/bin/cat /home/buildhome.dat)"
	get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
	TOKEN="$("${get_variable_value_script}" TOKEN 2>/dev/null || true)"
	[ -z "${VULTR_API_KEY:-}" ] && [ -n "${TOKEN:-}" ] && export VULTR_API_KEY="${TOKEN}"
	prompt_secret "VULTR_API_KEY" "Enter Vultr API v2 Key"
	for CMD in curl jq qemu-img; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for vultr driver: ${CMD}"
	done
}

vultr_api_url() {
	P="https"
	S="api"
	D="vultr"
	T="com"
	"${PRINTF:-printf}" '%s://%s.%s.%s%s' "${P}" "${S}" "${D}" "${T}" "$1"
}

ipify_url() {
	P="https"
	S="api"
	D="ipify"
	T="org"
	"${PRINTF:-printf}" '%s://%s.%s.%s' "${P}" "${S}" "${D}" "${T}"
}

vultr_api_call() {
	METHOD="$1"
	ENDPOINT="$2"
	PAYLOAD="${3:-}"
	FULL_URL="$(vultr_api_url "${ENDPOINT}")"

	if [ -n "${PAYLOAD}" ]; then
		RAW_RESP="$(curl -sS -w '\n%{http_code}' -X "${METHOD}" \
			-H "Authorization: Bearer ${VULTR_API_KEY}" \
			-H "Content-Type: application/json" \
			-d "${PAYLOAD}" "${FULL_URL}")"
	else
		RAW_RESP="$(curl -sS -w '\n%{http_code}' -X "${METHOD}" \
			-H "Authorization: Bearer ${VULTR_API_KEY}" \
			-H "Content-Type: application/json" \
			"${FULL_URL}")"
	fi

	HTTP_CODE="$("${PRINTF:-printf}" '%s' "${RAW_RESP}" | tail -n 1)"
	HTTP_BODY="$("${PRINTF:-printf}" '%s' "${RAW_RESP}" | sed '$d')"

	if [ "${HTTP_CODE}" -lt 200 ] || [ "${HTTP_CODE}" -ge 300 ]; then
		die "Vultr API ${METHOD} ${ENDPOINT} failed (HTTP ${HTTP_CODE}): ${HTTP_BODY}"
	fi
	"${PRINTF:-printf}" '%s' "${HTTP_BODY}"
}

driver_resolve_instance() {
	TARGET_NAME="$1"
	MATCH="$(vultr_api_call GET "/v2/instances?per_page=200" \

		| jq -c --arg n "${TARGET_NAME}" '[.instances[] | select(.label == $n)][0]')"
	INST_ID="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.id // empty')"
	INST_IP="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.main_ip // empty')"
	INST_REGION="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.region // empty')"
	INST_DISK_GB="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.disk // 25')"
}

vol_resolve_build_machine_id() {
	[ -n "${BUILD_MACHINE_ID:-}" ] && return 0

	ALL_INST="$(vultr_api_call GET "/v2/instances?per_page=200")"
	PUB_IP="$(curl -fsSL -m 4 "$(ipify_url)" 2>/dev/null || true)"
	CANDIDATE_IPS="$(hostname -I 2>/dev/null || true) ${PUB_IP}"

	for IP in ${CANDIDATE_IPS}; do
		BUILD_MACHINE_ID="$("${PRINTF:-printf}" '%s' "${ALL_INST}" | jq -r --arg ip "${IP}" '[.instances[] | select(.main_ip == $ip or .internal_ip == $ip)][0].id // empty')"
		[ -n "${BUILD_MACHINE_ID}" ] && break
	done

	if [ -z "${BUILD_MACHINE_ID}" ]; then
		MY_HOST="$(hostname -s 2>/dev/null || hostname 2>/dev/null || true)"
		[ -n "${MY_HOST}" ] && BUILD_MACHINE_ID="$("${PRINTF:-printf}" '%s' "${ALL_INST}" | jq -r --arg h "${MY_HOST}" '[.instances[] | select(.label == $h)][0].id // empty')"
	fi

	[ -n "${BUILD_MACHINE_ID}" ] && [ "${BUILD_MACHINE_ID}" != "null" ] \
		|| die "Build Machine is not in the same Vultr API account as VULTR_API_KEY (or pass BUILD_MACHINE_ID=<ID>)"
}

vol_create_and_attach() {
	V_LABEL="$1"; V_GB="$2"; V_TARGET="$3"
	RESP="$(vultr_api_call POST "/v2/blocks" \
		"{\"region\":\"${INST_REGION}\",\"size_gb\":${V_GB},\"label\":\"${V_LABEL}\",\"block_type\":\"high_perf\"}")"
	VOL_ID="$("${PRINTF:-printf}" '%s' "${RESP}" | jq -r '.block.id // empty')"
	[ -n "${VOL_ID}" ] && [ "${VOL_ID}" != "null" ] || die "Missing block storage ID in Vultr response"
	VOL_DEV="/dev/disk/by-id/virtio-${VOL_ID}"
	vol_attach "${VOL_ID}" "${V_TARGET}"
}

vol_attach() {
	V_ID="$1"; V_TARGET="$2"
	vultr_api_call POST "/v2/blocks/${V_ID}/attach" \
		"{\"instance_id\":\"${V_TARGET}\",\"live\":true}" >/dev/null
}

vol_detach() {
	V_ID="$1"
	vultr_api_call POST "/v2/blocks/${V_ID}/detach" \
		"{\"live\":true}" >/dev/null
}

vol_delete() {
	V_ID="$1"
	vultr_api_call DELETE "/v2/blocks/${V_ID}" >/dev/null
}

vol_wait_attached() {
	V_ID="$1"; WANT_ID="$2"; TRIES=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 3; TRIES=$((TRIES + 1))
		J="$(vultr_api_call GET "/v2/blocks/${V_ID}")"
		[ "$("${PRINTF:-printf}" '%s' "${J}" | jq -r '.block.status')" = "active" ] \
			&& [ "$("${PRINTF:-printf}" '%s' "${J}" | jq -r '.block.attached_to_instance')" = "${WANT_ID}" ] \
			&& return 0
	done
	die "Timed out waiting for Vultr block ${V_ID} to attach to ${WANT_ID}"
}

vol_wait_detached() {
	V_ID="$1"; TRIES=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 3; TRIES=$((TRIES + 1))
		J="$(vultr_api_call GET "/v2/blocks/${V_ID}")"
		[ "$("${PRINTF:-printf}" '%s' "${J}" | jq -r '.block.attached_to_instance // "null"')" = "null" ] && return 0
	done
	die "Timed out waiting for Vultr block ${V_ID} to detach"
}

driver_export_qcow2() {
	V_ID="$1"; _V_IP="$2"; OUT_FILE="$3"
	[ -n "${INST_REGION:-}" ] || INST_REGION="$(vultr_api_call GET "/v2/instances/${V_ID}" | jq -r '.instance.region')"
	[ -n "${INST_DISK_GB:-}" ] || INST_DISK_GB="$(vultr_api_call GET "/v2/instances/${V_ID}" | jq -r '.instance.disk // 25')"

	VOL_GB="$(( ${INST_DISK_GB} + 2 ))"
	[ "${VOL_GB}" -lt 10 ] && VOL_GB=10

	hotswap_export_qcow2 "${V_ID}" "${OUT_FILE}" "${VOL_GB}" "/dev/vda"

	log "Halting target Vultr instance ${V_ID}"
	vultr_api_call POST "/v2/instances/${V_ID}/halt" "{}" >/dev/null 2>&1 || true
}
