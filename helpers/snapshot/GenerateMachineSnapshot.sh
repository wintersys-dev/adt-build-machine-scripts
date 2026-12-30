#!/bin/sh
#: Name:        GenerateMachineSnapshot.sh
#: Purpose:     Creates a uniquely named native in-account cloud snapshot via a provider driver
#:              and prints the resulting snapshot ID to stdout.
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     1.1
set -e

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DRIVER_DIR="${SCRIPT_DIR}/drivers"

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
list_server_ids_script="${BUILD_HOME}/services/server/ListServerIDs.sh"

die() { printf "ERROR: %s\n" "$*" >&2; exit 1; }
log() { printf "==> %s\n" "$*" >&2; }

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
REGION="$("${get_variable_value_script}" REGION)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"

DRIVER_SCRIPT="${DRIVER_DIR}/${CLOUDHOST}.sh"
[ -x "${DRIVER_SCRIPT}" ] || die "Driver script not found or not executable: ${DRIVER_SCRIPT}"

printf "Select machine type to snapshot (1. authenticator, 2. reverse proxy, 3. autoscaler, 4. webserver, 5. database): " >&2
read -r response
while [ "$(printf '1 2 3 4 5' | grep -w "${response}")" = "" ]; do
	printf "Invalid input, enter 1-5: " >&2
	read -r response
done

case "${response}" in
	1) machine_type="auth"; machine_label="authenticator" ;;
	2) machine_type="-rp";  machine_label="reverseproxy" ;;
	3) machine_type="-as";  machine_label="autoscaler" ;;
	4) machine_type="ws";   machine_label="webserver" ;;
	5) machine_type="db";   machine_label="database" ;;
esac

machine_id="$("${list_server_ids_script}" "${machine_type}-${REGION}-${BUILD_IDENTIFIER}" | head -n 1)"
[ -n "${machine_id}" ] || die "No ${machine_label} instance found for build '${BUILD_IDENTIFIER}'"

export BUILD_HOME CLOUDHOST REGION BUILD_IDENTIFIER

#Create native cloud snapshot via provider driver and print snapshot ID
UNIQUE_ID="$(head -c 32 /dev/urandom | tr -dc 'a-zA-Z0-9' | head -c 4)"
SNAP_LABEL="$(printf 'adt-%s-%s-%s' "${CLOUDHOST}" "${machine_label}" "${UNIQUE_ID}" | cut -c1-50)"
log "Creating native ${CLOUDHOST} snapshot '${SNAP_LABEL}'..."
SNAPSHOT_ID="$("${DRIVER_SCRIPT}" snapshot "${machine_id}" "${SNAP_LABEL}")"
[ -n "${SNAPSHOT_ID}" ] && [ "${SNAPSHOT_ID}" != "null" ] || die "Snapshot creation failed on ${CLOUDHOST}"

printf '%s\n' "${SNAPSHOT_ID}"

