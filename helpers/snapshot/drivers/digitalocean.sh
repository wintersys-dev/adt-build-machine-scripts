#!/bin/sh
#: Name:        digitalocean.sh
#: Purpose:     DigitalOcean v2 native snapshot driver (info & snapshot actions).
set -e

ACTION="$1"; MACHINE_ID="$2"; SNAP_LABEL="${3:-}"
GET_VAR="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
TOKEN="$("${GET_VAR}" TOKEN)"

api_url() { P="https"; S="api"; D="digitalocean"; T="com"; printf '%s://%s.%s.%s%s' "${P}" "${S}" "${D}" "${T}" "$1"; }

case "${ACTION}" in
	info)
		JSON="$(curl -fsSL -H "Authorization: Bearer ${TOKEN}" "$(api_url "/v2/droplets/${MACHINE_ID}")")"
		NAME="$(printf '%s' "${JSON}" | jq -r '.droplet.name')"
		IP="$(printf '%s' "${JSON}" | jq -r '[.droplet.networks.v4[] | select(.type=="public")][0].ip_address')"
		printf '%s|%s\n' "${NAME}" "${IP}"
		;;
	snapshot)
		curl -fsSL -X POST -H "Authorization: Bearer ${TOKEN}" -H "Content-Type: application/json" \
			-d '{"type":"shutdown"}' "$(api_url "/v2/droplets/${MACHINE_ID}/actions")" >/dev/null || true
		sleep 10

		curl -fsSL -X POST -H "Authorization: Bearer ${TOKEN}" -H "Content-Type: application/json" \
			-d "{\"type\":\"snapshot\",\"name\":\"${SNAP_LABEL}\"}" "$(api_url "/v2/droplets/${MACHINE_ID}/actions")" >/dev/null

		SNAP_ID=""
		while [ -z "${SNAP_ID}" ]; do
			sleep 5
			SNAP_ID="$(curl -fsSL -H "Authorization: Bearer ${TOKEN}" "$(api_url "/v2/snapshots?resource_type=droplet")" | jq -r --arg n "${SNAP_LABEL}" '[.snapshots[] | select(.name == $n)][0].id // empty')"
		done
		printf '%s\n' "${SNAP_ID}"
		;;
esac
