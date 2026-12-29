#!/bin/sh
#: Name:        linode.sh
#: Purpose:     Linode v4 native snapshot driver (info & snapshot actions).
set -e

ACTION="$1"; MACHINE_ID="$2"; SNAP_LABEL="${3:-}"
GET_VAR="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
TOKEN="$("${GET_VAR}" TOKEN)"

api_url() { P="https"; S="api"; D="linode"; T="com"; printf '%s://%s.%s.%s%s' "${P}" "${S}" "${D}" "${T}" "$1"; }

case "${ACTION}" in
	info)
		JSON="$(curl -fsSL -H "Authorization: Bearer ${TOKEN}" "$(api_url "/v4/linode/instances/${MACHINE_ID}")")"
		printf '%s|%s\n' "$(printf '%s' "${JSON}" | jq -r '.label')" "$(printf '%s' "${JSON}" | jq -r '.ipv4[0]')"
		;;
	snapshot)
		curl -fsSL -X POST -H "Authorization: Bearer ${TOKEN}" "$(api_url "/v4/linode/instances/${MACHINE_ID}/shutdown")" "{}" >/dev/null
		while [ "$(curl -fsSL -H "Authorization: Bearer ${TOKEN}" "$(api_url "/v4/linode/instances/${MACHINE_ID}")" | jq -r '.status')" != "offline" ]; do sleep 4; done

		DISK_ID="$(curl -fsSL -H "Authorization: Bearer ${TOKEN}" "$(api_url "/v4/linode/instances/${MACHINE_ID}/disks")" | jq -r '[.data[] | select(.filesystem != "swap")][0].id')"
		SNAP_ID="$(curl -fsSL -X POST -H "Authorization: Bearer ${TOKEN}" -H "Content-Type: application/json" \
			-d "{\"disk_id\":${DISK_ID},\"label\":\"${SNAP_LABEL}\"}" "$(api_url "/v4/images")" | jq -r '.id')"

		while [ "$(curl -fsSL -H "Authorization: Bearer ${TOKEN}" "$(api_url "/v4/images/${SNAP_ID}")" | jq -r '.status')" != "available" ]; do sleep 5; done
		printf '%s\n' "${SNAP_ID}"
		;;
esac
