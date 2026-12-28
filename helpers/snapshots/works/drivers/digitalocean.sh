#!/bin/sh
#: Name:        digitalocean.sh
#: Purpose:     DigitalOcean API v2 driver using shared Block Storage hot-swap engine
#:              (browser-safe URL construction, GetVariableValue TOKEN lookup & full HTTP error output)
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     6.3

. "${DRIVER_DIR}/volume_hotswap_common.sh"

driver_check_dependencies() {
	BUILD_HOME="$(/bin/cat /home/buildhome.dat)"
	get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
	TOKEN="$("${get_variable_value_script}" TOKEN 2>/dev/null || true)"
	[ -z "${DIGITALOCEAN_ACCESS_TOKEN:-}" ] && [ -n "${TOKEN:-}" ] && export DIGITALOCEAN_ACCESS_TOKEN="${TOKEN}"
	prompt_secret "DIGITALOCEAN_ACCESS_TOKEN" "Enter DigitalOcean API v2 Token"
	for CMD in curl jq qemu-img; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for digitalocean driver: ${CMD}"
	done
}

do_api_url() {
	P="https"
	S="api"
	D="digitalocean"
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

do_api_call() {
	METHOD="$1"
	ENDPOINT="$2"
	PAYLOAD="${3:-}"
	FULL_URL="$(do_api_url "${ENDPOINT}")"

	if [ -n "${PAYLOAD}" ]; then
		RAW_RESP="$(curl -sS -w '\n%{http_code}' -X "${METHOD}" \
			-H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" \
			-H "Content-Type: application/json" \
			-d "${PAYLOAD}" "${FULL_URL}")"
	else
		RAW_RESP="$(curl -sS -w '\n%{http_code}' -X "${METHOD}" \
			-H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" \
			-H "Content-Type: application/json" \
			"${FULL_URL}")"
	fi

	HTTP_CODE="$("${PRINTF:-printf}" '%s' "${RAW_RESP}" | tail -n 1)"
	HTTP_BODY="$("${PRINTF:-printf}" '%s' "${RAW_RESP}" | sed '$d')"

	if [ "${HTTP_CODE}" -lt 200 ] || [ "${HTTP_CODE}" -ge 300 ]; then
		die "DigitalOcean API ${METHOD} ${ENDPOINT} failed (HTTP ${HTTP_CODE}): ${HTTP_BODY}"
	fi
	"${PRINTF:-printf}" '%s' "${HTTP_BODY}"
}

driver_resolve_instance() {
	TARGET_NAME="$1"
	MATCH="$(do_api_call GET "/v2/droplets?per_page=200" \

		| jq -c --arg n "${TARGET_NAME}" '[.droplets[] | select(.name == $n)][0]')"
	INST_ID="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.id // empty')"
	INST_IP="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '[.networks.v4[] | select(.type == "public")][0].ip_address // empty')"
	INST_REGION="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.region.slug // empty')"
	INST_DISK_GB="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.disk // 25')"
}

vol_resolve_build_machine_id() {
	[ -n "${BUILD_MACHINE_ID:-}" ] && return 0

	ALL_DROPLETS="$(do_api_call GET "/v2/droplets?per_page=200")"
	PUB_IP="$(curl -fsSL -m 4 "$(ipify_url)" 2>/dev/null || true)"
	CANDIDATE_IPS="$(hostname -I 2>/dev/null || true) ${PUB_IP}"

	for IP in ${CANDIDATE_IPS}; do
		BUILD_MACHINE_ID="$("${PRINTF:-printf}" '%s' "${ALL_DROPLETS}" | jq -r --arg ip "${IP}" '[.droplets[] | select(.networks.v4[].ip_address == $ip)][0].id // empty')"
		[ -n "${BUILD_MACHINE_ID}" ] && break
	done

	if [ -z "${BUILD_MACHINE_ID}" ]; then
		MY_HOST="$(hostname -s 2>/dev/null || hostname 2>/dev/null || true)"
		[ -n "${MY_HOST}" ] && BUILD_MACHINE_ID="$("${PRINTF:-printf}" '%s' "${ALL_DROPLETS}" | jq -r --arg h "${MY_HOST}" '[.droplets[] | select(.name == $h)][0].id // empty')"
	fi

	[ -n "${BUILD_MACHINE_ID}" ] && [ "${BUILD_MACHINE_ID}" != "null" ] \
		|| die "Build Machine is not in the same DigitalOcean API account as DIGITALOCEAN_ACCESS_TOKEN (or pass BUILD_MACHINE_ID=<ID>)"
}

vol_create_and_attach() {
	V_LABEL="$1"; V_GB="$2"; V_TARGET="$3"
	RESP="$(do_api_call POST "/v2/volumes" \
		"{\"size_gigabytes\":${V_GB},\"name\":\"${V_LABEL}\",\"region\":\"${INST_REGION}\",\"filesystem_type\":\"\"}")"
	VOL_ID="$("${PRINTF:-printf}" '%s' "${RESP}" | jq -r '.volume.id // empty')"
	[ -n "${VOL_ID}" ] && [ "${VOL_ID}" != "null" ] || die "Missing volume ID in DigitalOcean response"
	VOL_DEV="/dev/disk/by-id/scsi-0DO_Volume_${V_LABEL}"
	vol_attach "${VOL_ID}" "${V_TARGET}"
}

vol_attach() {
	V_ID="$1"; V_TARGET="$2"
	do_api_call POST "/v2/volumes/${V_ID}/actions" \
		"{\"type\":\"attach\",\"droplet_id\":${V_TARGET},\"region\":\"${INST_REGION}\"}" >/dev/null
}

vol_detach() {
	V_ID="$1"; V_TARGET="${2:-}"
	if [ -n "${V_TARGET}" ]; then
		do_api_call POST "/v2/volumes/${V_ID}/actions" \
			"{\"type\":\"detach\",\"droplet_id\":${V_TARGET},\"region\":\"${INST_REGION}\"}" >/dev/null
	else
		CUR_DROPLET="$(do_api_call GET "/v2/volumes/${V_ID}" | jq -r '.volume.droplet_ids[0] // empty')"
		[ -n "${CUR_DROPLET}" ] && do_api_call POST "/v2/volumes/${V_ID}/actions" \
			"{\"type\":\"detach\",\"droplet_id\":${CUR_DROPLET},\"region\":\"${INST_REGION}\"}" >/dev/null
	fi
}

vol_delete() {
	V_ID="$1"
	do_api_call DELETE "/v2/volumes/${V_ID}" >/dev/null
}

vol_wait_attached() {
	V_ID="$1"; WANT_ID="$2"; TRIES=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 3; TRIES=$((TRIES + 1))
		ATTACHED="$(do_api_call GET "/v2/volumes/${V_ID}" | jq -r '.volume.droplet_ids[0] // "null"')"
		[ "${ATTACHED}" = "${WANT_ID}" ] && return 0
	done
	die "Timed out waiting for DigitalOcean volume ${V_ID} to attach to ${WANT_ID}"
}

vol_wait_detached() {
	V_ID="$1"; TRIES=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 3; TRIES=$((TRIES + 1))
		CNT="$(do_api_call GET "/v2/volumes/${V_ID}" | jq -r '.volume.droplet_ids | length')"
		[ "${CNT}" -eq 0 ] && return 0
	done
	die "Timed out waiting for DigitalOcean volume ${V_ID} to detach"
}

driver_export_qcow2() {
	D_ID="$1"; _D_IP="$2"; OUT_FILE="$3"
	[ -n "${INST_REGION:-}" ] || INST_REGION="$(do_api_call GET "/v2/droplets/${D_ID}" | jq -r '.droplet.region.slug')"
	[ -n "${INST_DISK_GB:-}" ] || INST_DISK_GB="$(do_api_call GET "/v2/droplets/${D_ID}" | jq -r '.droplet.disk // 25')"

	VOL_GB="$(( ${INST_DISK_GB} + 2 ))"
	[ "${VOL_GB}" -lt 10 ] && VOL_GB=10

	hotswap_export_qcow2 "${D_ID}" "${OUT_FILE}" "${VOL_GB}" "/dev/vda"

	log "Shutting down target Droplet ${D_ID}"
	do_api_call POST "/v2/droplets/${D_ID}/actions" '{"type":"shutdown"}' >/dev/null 2>&1 || true
}
