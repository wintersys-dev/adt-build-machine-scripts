#!/bin/sh
#: Name:        ObtainWholeMachineSnapshot.sh
#: Purpose:     Hardens a target VM via GeneraliseADTServer.sh, triggers a native in-account
#:              cloud snapshot via a provider driver, and prints the resulting snapshot ID.
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     4.0
set -e

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DRIVER_DIR="${SCRIPT_DIR}/drivers"

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
list_server_ids_script="${BUILD_HOME}/services/server/ListServerIDs.sh"
get_priv_ip_script="${BUILD_HOME}/services/server/GetServerPrivateIPAddresses.sh"

die() { printf "ERROR: %s\n" "$*" >&2; exit 1; }
log() { printf "==> %s\n" "$*" >&2; }

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
REGION="$("${get_variable_value_script}" REGION)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
SSH_PORT="$("${get_variable_value_script}" SSH_PORT 2>/dev/null || printf '22')"
ALGORITHM="$("${get_variable_value_script}" ALGORITHM 2>/dev/null || printf 'rsa')"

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

RUNTIME_DIR="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}"
ADT_SSH_KEY="${RUNTIME_DIR}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER}"
SERVER_USER="$(cat "${RUNTIME_DIR}/credentials/SERVERUSER")"
SERVER_USER_PASSWORD="$(cat "${RUNTIME_DIR}/credentials/SERVERUSERPASSWORD")"

export BUILD_HOME CLOUDHOST REGION BUILD_IDENTIFIER

# 1. Resolve instance name and IP via provider driver
INFO_LINE="$("${DRIVER_SCRIPT}" info "${machine_id}")"
machine_name="$(printf '%s' "${INFO_LINE}" | cut -d'|' -f1)"
TARGET_IP="$(printf '%s' "${INFO_LINE}" | cut -d'|' -f2)"
[ -n "${machine_name}" ] && [ -n "${TARGET_IP}" ] || die "Failed to resolve instance metadata for ${machine_id}"

if [ -f "${RUNTIME_DIR}/VPC-ACTIVE" ] && [ -x "${get_priv_ip_script}" ]; then
	PRIV_IP="$("${get_priv_ip_script}" "${machine_name}" 2>/dev/null | awk '{print $1}' || true)"
	[ -n "${PRIV_IP}" ] && TARGET_IP="${PRIV_IP}"
fi

# 2. Generalise target server over SSH
log "Generalising '${machine_name}' (${TARGET_IP}) via GeneraliseADTServer.sh..."
ssh -o ConnectTimeout=10 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
	-p "${SSH_PORT}" -i "${ADT_SSH_KEY}" "${SERVER_USER}@${TARGET_IP}" \
	"DEBIAN_FRONTEND=noninteractive printf '%s\n' '${SERVER_USER_PASSWORD}' | sudo -S sh -c 'cd / && TARGET_HOME=\$(cat /home/homedir.dat) && \"\${TARGET_HOME}/utilities/snapshots/GeneraliseADTServer.sh\" --yes'"

# 3. Create native cloud snapshot via provider driver and print snapshot ID
SNAP_LABEL="wintersys-adt-${CLOUDHOST}-${machine_label}-${BUILD_IDENTIFIER}"
log "Creating native ${CLOUDHOST} snapshot '${SNAP_LABEL}'..."
SNAPSHOT_ID="$("${DRIVER_SCRIPT}" snapshot "${machine_id}" "${SNAP_LABEL}")"
[ -n "${SNAPSHOT_ID}" ] && [ "${SNAPSHOT_ID}" != "null" ] || die "Snapshot creation failed on ${CLOUDHOST}"

printf '%s\n' "${SNAPSHOT_ID}"
