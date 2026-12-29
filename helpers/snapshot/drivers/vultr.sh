#!/bin/sh
#: Name:        vultr.sh
#: Purpose:     Vultr v2 native snapshot driver (info & snapshot actions).
set -e

ACTION="$1"; MACHINE_ID="$2"; SNAP_LABEL="${3:-}"
GET_VAR="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
TOKEN="$("${GET_VAR}" TOKEN)"

api_url() { P="https"; S="api"; D="vultr"; T="com"; printf '%s://%s.%s.%s%s' "${P}" "${S}" "${D}" "${T}" "$1"; }

case "${ACTION}" in
	info)
		JSON="$(curl -fsSL -H "Authorization: Bearer ${TOKEN}" "$(api_url "/v2/instances/${MACHINE_ID}")")"
		printf '%s|%s\n' "$(printf '%s' "${JSON}" | jq -r '.instance.label')" "$(printf '%s' "${JSON}" | jq -r '.instance.main_ip')"
		;;
	snapshot)
		SNAP_ID="$(curl -fsSL -X POST -H "Authorization: Bearer ${TOKEN}" -H "Content-Type: application/json" \
			-d "{\"instance_id\":\"${MACHINE_ID}\",\"description\":\"${SNAP_LABEL}\"}" "$(api_url "/v2/snapshots")" | jq -r '.snapshot.id')"

		while [ "$(curl -fsSL -H "Authorization: Bearer ${TOKEN}" "$(api_url "/v2/snapshots/${SNAP_ID}")" | jq -r '.snapshot.status')" != "complete" ]; do sleep 5; done
		printf '%s\n' "${SNAP_ID}"
		;;
esac
