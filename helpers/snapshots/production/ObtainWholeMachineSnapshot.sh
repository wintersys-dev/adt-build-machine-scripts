#!/bin/sh
#: Name:        ObtainWholeMachineSnapshot.sh
#: Purpose:     Interactive 1-5 role selector -> GenerateSnapshot.sh -> PublishRelease.sh.
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     2.0
set -e

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
list_server_ids_script="${BUILD_HOME}/services/server/ListServerIDs.sh"
generate_snapshot_script="${BUILD_HOME}/utilities/snapshot/GenerateSnapshot.sh"
publish_release_script="${BUILD_HOME}/services/git/PublishRelease.sh"

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
REGION="$("${get_variable_value_script}" REGION)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"

"${ECHO}" "Do you want to snapshot an 1. authenticator, 2. reverse proxy, 3. autoscaler, 4. webserver or 5. database machine type?"
read -r response
while [ "$("${ECHO}" "1 2 3 4 5" | "${GREP}" -w "${response}")" = "" ]; do
	"${ECHO}" "Invalid input, please try again"
	read -r response
done

case "${response}" in
	1) machine_type="auth"; machine_label="authenticator" ;;
	2) machine_type="-rp";  machine_label="reverseproxy" ;;
	3) machine_type="-as";  machine_label="autoscaler" ;;
	4) machine_type="ws";   machine_label="webserver" ;;
	5) machine_type="db";   machine_label="database" ;;
esac

machine_id="$("${list_server_ids_script}" "${machine_type}-${REGION}-${BUILD_IDENTIFIER}" | "${HEAD}" -n 1)"
[ -n "${machine_id}" ] || { "${ECHO}" "No ${machine_label} instance found."; exit 1; }

if [ "${CLOUDHOST}" = "linode" ]; then
	TOKEN="$("${get_variable_value_script}" TOKEN)"
	P="https"; S="api"; D="linode"; T="com"
	machine_name="$(curl -fsSL -H "Authorization: Bearer ${TOKEN}" "${P}://${S}.${D}.${T}/v4/linode/instances/${machine_id}" | jq -r '.label')"
elif [ "${CLOUDHOST}" = "digitalocean" ]; then
	TOKEN="$("${get_variable_value_script}" TOKEN)"
	P="https"; S="api"; D="digitalocean"; T="com"
	machine_name="$(curl -fsSL -H "Authorization: Bearer ${TOKEN}" "${P}://${S}.${D}.${T}/v2/droplets/${machine_id}" | jq -r '.droplet.name')"
elif [ "${CLOUDHOST}" = "vultr" ]; then
	TOKEN="$("${get_variable_value_script}" TOKEN)"
	P="https"; S="api"; D="vultr"; T="com"
	machine_name="$(curl -fsSL -H "Authorization: Bearer ${TOKEN}" "${P}://${S}.${D}.${T}/v2/instances/${machine_id}" | jq -r '.instance.label')"
elif [ "${CLOUDHOST}" = "exoscale" ]; then
	ACCESS_KEY="$("${get_variable_value_script}" ACCESS_KEY)"
	SECRET_KEY="$("${get_variable_value_script}" SECRET_KEY)"
	P="https"; S="api-${REGION}"; D="exoscale"; T="com"
	EXPIRY="$(( $(date +%s) + 600 ))"
	SIG="$("${PRINTF}" 'GET /v2/instance/%s\n\n\n\n%s' "${machine_id}" "${EXPIRY}" | openssl dgst -sha256 -hmac "${SECRET_KEY}" -binary | openssl base64 -A)"
	machine_name="$(curl -fsSL -H "Authorization: EXO2-HMAC-SHA256 credential=${ACCESS_KEY},expires=${EXPIRY},signature=${SIG}" "${P}://${S}.${D}.${T}/v2/instance/${machine_id}" | jq -r '.name')"
fi

"${generate_snapshot_script}" --provider "${CLOUDHOST}" --role "${machine_label}" --build-id "${BUILD_IDENTIFIER}" --region "${REGION}" --name "${machine_name}"

SNAP_DIR="/var/tmp/wintersys-snapshots"
QCOW_PATH="$(ls -t "${SNAP_DIR}/wintersys-adt-${CLOUDHOST}-${machine_label}-"*.qcow2 2>/dev/null | "${HEAD}" -n 1)"
MANIFEST_PATH="${QCOW_PATH%.qcow2}.manifest"

"${ECHO}" "Publish ${QCOW_PATH} to Git release now? [y/N]:"
read -r pub_ans
case "${pub_ans}" in
	y|Y|yes|YES)
		"${ECHO}" "Enter target repository name:"; read -r repo_name
		"${ECHO}" "Enter release tag (e.g., v1.0.0):"; read -r rel_tag
		for ASSET in "${QCOW_PATH}" "${MANIFEST_PATH}"; do
			"${publish_release_script}" "${repo_name}" "${rel_tag}" "${ASSET}"
		done
		"${ECHO}" "Published cleanly under tag '${rel_tag}'!" ;;
esac
