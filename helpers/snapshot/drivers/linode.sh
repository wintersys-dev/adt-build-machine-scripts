#!/bin/sh
#: Name:        linode.sh
#: Purpose:     Linode v4 native snapshot driver (info & snapshot actions).
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     4.1
set -e

ACTION="$1"; MACHINE_ID="$2"; SNAP_LABEL="${3:-}"
GET_VAR="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
TOKEN="$("${GET_VAR}" TOKEN)"

die() { printf "ERROR: %s\n" "$*" >&2; exit 1; }
api_url() { P="https"; S="api"; D="linode"; T="com"; printf '%s://%s.%s.%s%s' "${P}" "${S}" "${D}" "${T}" "$1"; }

linode_call() {
	METHOD="$1"; ENDPOINT="$2"; BODY="${3:-}"
	if [ -n "${BODY}" ]; then
		RAW="$(curl -sS -w '\n%{http_code}' -X "${METHOD}" -H "Authorization: Bearer ${TOKEN}" -H "Content-Type: application/json" -d "${BODY}" "$(api_url "${ENDPOINT}")")"
	else
		RAW="$(curl -sS -w '\n%{http_code}' -X "${METHOD}" -H "Authorization: Bearer ${TOKEN}" -H "Content-Type: application/json" "$(api_url "${ENDPOINT}")")"
	fi
	CODE="$(printf '%s' "${RAW}" | tail -n 1)"
	RESP="$(printf '%s' "${RAW}" | sed '$d')"
	[ "${CODE}" -ge 200 ] && [ "${CODE}" -lt 300 ] || die "Linode ${METHOD} ${ENDPOINT} failed (HTTP ${CODE}): ${RESP}"
	printf '%s' "${RESP}"
}

case "${ACTION}" in
	info)
		JSON="$(linode_call GET "/v4/linode/instances/${MACHINE_ID}")"
		printf '%s|%s\n' "$(printf '%s' "${JSON}" | jq -r '.label')" "$(printf '%s' "${JSON}" | jq -r '.ipv4[0]')"
		;;
	snapshot)
		CUR_ST="$(linode_call GET "/v4/linode/instances/${MACHINE_ID}" | jq -r '.status')"
		if [ "${CUR_ST}" != "offline" ]; then
			linode_call POST "/v4/linode/instances/${MACHINE_ID}/shutdown" "{}" >/dev/null
			while [ "$(linode_call GET "/v4/linode/instances/${MACHINE_ID}" | jq -r '.status')" != "offline" ]; do sleep 4; done
		fi

		OLD_IDS="$(linode_call GET "/v4/images" | jq -r --arg l "${SNAP_LABEL}" '.data[] | select(.label == $l) | .id')"
		for OLD_ID in ${OLD_IDS}; do
			ENC_ID="$(printf '%s' "${OLD_ID}" | sed 's|private/||')"
			linode_call DELETE "/v4/images/${ENC_ID}" >/dev/null 2>&1 || true
		done

		DISK_ID="$(linode_call GET "/v4/linode/instances/${MACHINE_ID}/disks" | jq -r '[.data[] | select(.filesystem != "swap")][0].id')"
		[ -n "${DISK_ID}" ] && [ "${DISK_ID}" != "null" ] || die "Could not find root disk on Linode ${MACHINE_ID}"

		SNAP_ID="$(linode_call POST "/v4/images" "{\"disk_id\":${DISK_ID},\"label\":\"${SNAP_LABEL}\"}" | jq -r '.id')"
		[ -n "${SNAP_ID}" ] && [ "${SNAP_ID}" != "null" ] || die "Failed to create Linode image from disk ${DISK_ID}"

		while [ "$(linode_call GET "/v4/images/${SNAP_ID}" | jq -r '.status')" != "available" ]; do sleep 5; done
		printf '%s\n' "${SNAP_ID}"
		;;
esac

