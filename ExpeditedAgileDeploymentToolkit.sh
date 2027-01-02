#Removing those scattered filesystem marker files (ACTIVE_CLOUDHOST, ACTIVE_BUILD_IDENTIFIER, /root/HARDCORE, /root/PARAMETER, BUILDING_ON_LAPTOP) is going to make the codebase dramatically cleaner.
#When you jump into that cleanup tomorrow, a quick grep -rnE 'ACTIVE_CLOUDHOST|ACTIVE_BUILD_IDENTIFIER|HARDCORE|PARAMETER|BUILDING_ON_LAPTOP' . across your build scripts will give you the exact checklist of every remaining reference to replace with GetVariableValue.sh.
#Sleep well tonight—we'll pick right back up with that cleanup whenever you're ready!
#Tomorrow when you're ready, we can:
#• Audit and strip out all remaining ACTIVE_CLOUDHOST / ACTIVE_BUILD_IDENTIFIER / HARDCORE / PARAMETER marker-file references across your helper scripts
#• Test the 4-phase ExpeditedAgileDeploymentToolkit.sh + /proc GetVariableValue.sh flow
#• Test the SSH Boot Callbacks + ProvisionFleet.sh pipeline




#!/bin/sh
#: Name:        ExpeditedAgileDeploymentToolkit.sh
#: Path:        ExpeditedAgileDeploymentToolkit.sh
#: Purpose:     Non-interactive, config-driven build-machine orchestrator structured into
#:              four explicit phases: Installing, Initialising, Building, and Finalising.
#: Author:      Peter Winter
#: Date:        02/01/2027
#: Version:     3.6
#:
#: Usage:       ExpeditedAgileDeploymentToolkit.sh [CONFIG_FILE]
#:              ExpeditedAgileDeploymentToolkit.sh [-h|--help]
###################################################################################
# License Agreement:
# This file is part of The Wintersys Agile Deployment Toolkit.
# The Agile Deployment Toolkit is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
# The Agile Deployment Toolkit is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
# You should have received a copy of the GNU General Public License
# along with The Agile Deployment Toolkit.  If not, see <http://gnu.org>.
############################################################################
set -eu

script_dir="$(CDPATH= cd -P -- "$(dirname -- "$0")" && pwd -P)"
current_dir="$(pwd -P)"

if [ "${script_dir}" = "${current_dir}" ]
then
	BUILD_HOME="$(pwd)"
	printf '%s\n' "${BUILD_HOME}" > /home/buildhome.dat
else
	printf 'ERROR: Run this script from its own directory (%s), not %s.\n' "${script_dir}" "${current_dir}" >&2
	exit 1
fi

[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"

status()
{
	"${log_status_messages_script}" "$1" "${2:-}"
}

####################added

/bin/cp /root/build_environment /home/deployment.conf

######################added


# Atomically claim incoming deployment config into a PID-scoped environment file
INCOMING_CONFIG="${1:-/home/deployment.conf}"
[ -r "${INCOMING_CONFIG}" ] || { printf 'ERROR: Deployment config not readable: %s\n' "${INCOMING_CONFIG}" >&2; exit 1; }

PID_ENV_FILE="${BUILD_HOME}/runtime/build_environment.$$"
"${MKDIR:-mkdir}" -p "${BUILD_HOME}/runtime"
"${MV:-mv}" -f "${INCOMING_CONFIG}" "${PID_ENV_FILE}"

# Extract core deployment identifiers via GetVariableValue.sh (/proc parent-PID lookup)
CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILDOS="$("${get_variable_value_script}" BUILDOS)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"

[ -n "${CLOUDHOST}" ]        || { printf 'ERROR: CLOUDHOST missing in config\n' >&2; exit 1; }
[ -n "${BUILDOS}" ]          || { printf 'ERROR: BUILDOS missing in config\n' >&2; exit 1; }
[ -n "${BUILD_IDENTIFIER}" ] || { printf 'ERROR: BUILD_IDENTIFIER missing in config\n' >&2; exit 1; }

export CLOUDHOST BUILDOS BUILD_IDENTIFIER
export USER="$("${WHOAMI:-whoami}")"
export PUBLIC_KEY_NAME="AGILE_TOOLKIT_PUBLIC_KEY"

"${CHMOD:-chmod}" -R 700 "${BUILD_HOME}/."
export BUILD_MACHINE_IP="$("${BUILD_HOME}/helpers/services/GetBuildMachineIP.sh")"

# Prepare build-specific runtime directory and archive any previous run logs
RUNTIME_BUILD_DIR="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}"
"${MKDIR:-mkdir}" -p "${RUNTIME_BUILD_DIR}/logs"

out_file="${RUNTIME_BUILD_DIR}/logs/build_output_stream.log"
err_file="${RUNTIME_BUILD_DIR}/logs/build_error_stream.log"
status_file="${RUNTIME_BUILD_DIR}/logs/build_status_stream.log"

if [ -f "${out_file}" ] || [ -f "${err_file}" ] || [ -f "${status_file}" ]
then
	archive_dir="${RUNTIME_BUILD_DIR}/logs/archive/$("${DATE:-date}" +%Y%m%d-%H%M%S)"
	"${MKDIR:-mkdir}" -p "${archive_dir}"
	for log_path in "${out_file}" "${err_file}" "${status_file}"
	do
		[ -f "${log_path}" ] && "${MV:-mv}" "${log_path}" "${archive_dir}/"
	done
fi

for stale_entry in "${RUNTIME_BUILD_DIR:?}/"*
do
	[ "${stale_entry}" = "${RUNTIME_BUILD_DIR}/logs" ] && continue
	[ -e "${stale_entry}" ] && "${RM:-rm}" -rf "${stale_entry}"
done

exec 1>>"${out_file}"
exec 2>>"${err_file}"

# ==============================================================================
# PHASE 1: INSTALLING (Build-machine base & optional software packages)
# ==============================================================================
phase_installing()
{
	status "=== PHASE 1: INSTALLING ==="
	"${BUILD_HOME}/installation/InstallSoftware.sh"
	"${BUILD_HOME}/installation/InstallOptionalSoftware.sh"
}
# ==============================================================================
# PHASE 2: INITIALISING (Keepalive, compatibility, networking, config, DB & SSL)
# ==============================================================================
phase_initialising()
{
	status "=== PHASE 2: INITIALISING ==="

	"${BUILD_HOME}/initialisation/InitialiseLongLastingConnection.sh"
	"${BUILD_HOME}/initialisation/InitialiseCompatibilityChecks.sh"
	"${BUILD_HOME}/initialisation/InitialisePrivateNetworking.sh" "${CLOUDHOST}"

	SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"
	WEBSITE_DISPLAY_NAME="$("${get_variable_value_script}" WEBSITE_DISPLAY_NAME | "${SED:-sed}" "s/'//g; s/ /_/g")"
	BUILD_FROM_SNAPSHOT="$("${get_variable_value_script}" BUILD_FROM_SNAPSHOT)"
	BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
	BUILD_ARCHIVE_CHOICE="$("${get_variable_value_script}" BUILD_ARCHIVE_CHOICE)"
	NO_AUTHENTICATORS="$("${get_variable_value_script}" NO_AUTHENTICATORS)"

	export WEBSITE_DISPLAY_NAME

	"${RM:-rm}" -f "${BUILD_HOME}/runtime/BUILDMACHINEPORT:"*
	"${TOUCH:-touch}" "${BUILD_HOME}/runtime/BUILDMACHINEPORT:${SSH_PORT}"

	"${BUILD_HOME}/initialisation/InitialiseDirectoryStructure.sh" "${CLOUDHOST}" "${BUILD_IDENTIFIER}"
	"${BUILD_HOME}/initialisation/InitialiseCloudhostConfig.sh"
	"${BUILD_HOME}/selection/SelectSMTPSettings.sh"
	"${BUILD_HOME}/initialisation/InitialiseServerUserCredentials.sh"

	if [ "${BUILD_FROM_SNAPSHOT:-0}" = "1" ]
	then
		export SNAPSHOT_ID="$("${BUILD_HOME}/initialisation/InitialiseSnapshots.sh")"
	fi

	"${BUILD_HOME}/initialisation/InitialiseUniqueConfigDatastore.sh"
	"${BUILD_HOME}/initialisation/PreFlightChecks.sh"

	if [ "${BUILD_MACHINE_VPC:-0}" = "1" ]
	then
		status "Checking build machine VPC network"
		if ! "${BUILD_HOME}/services/server/CheckBuildMachineVPC.sh" "${BUILD_MACHINE_IP}"
		then
			status "ERROR: Build machine is not attached to a VPC when BUILD_MACHINE_VPC=1"
			exit 1
		fi
		"${TOUCH:-touch}" "${RUNTIME_BUILD_DIR}/VPC-ACTIVE"
	else
		"${RM:-rm}" -f "${RUNTIME_BUILD_DIR}/VPC-ACTIVE"
	fi

	"${BUILD_HOME}/processing/PreProcessingMessages.sh"

	if [ "${BUILD_ARCHIVE_CHOICE}" != "virgin" ]
	then
		status "Interrogating application type"
		if ! "${BUILD_HOME}/application/InterrogateApplicationType.sh"
		then
			status "ERROR: Application interrogation failed"
			exit 1
		fi
	fi

	if [ "${BUILD_FROM_SNAPSHOT:-0}" != "1" ]
	then
		"${BUILD_HOME}/initialisation/InitialiseSecurityKeys.sh"
	fi

	DATABASE_INSTALLATION_TYPE="$("${get_variable_value_script}" DATABASE_INSTALLATION_TYPE)"
	if [ "${DATABASE_INSTALLATION_TYPE}" = "DBaaS" ]
	then
		"${BUILD_HOME}/services/database/dbaas/ProvisionDBaaS.sh"
		"${adjust_dbaas_firewall_script:-${BUILD_HOME}/services/database/dbaas/AdjustDBaaSFirewall.sh}"
	else
		"${BUILD_HOME}/services/database/selfmanaged/InitialiseCredentials.sh"
	fi

	"${BUILD_HOME}/initialisation/InitialiseCloudInit.sh"

	if [ "${NO_AUTHENTICATORS:-0}" != "0" ]
	then
		"${BUILD_HOME}/initialisation/InitialiseNewSSLCertificate.sh" "yes" || { status "ERROR: Failed to initialise Authenticator SSL Certificate"; exit 1; }
	fi

	"${BUILD_HOME}/initialisation/InitialiseNewSSLCertificate.sh" "no" || { status "ERROR: Failed to initialise SSL Certificate"; exit 1; }

	# Append resolved runtime environment into PID-scoped file and archive to per-build runtime dir
	"${ENV:-env}" >> "${PID_ENV_FILE}" 2>/dev/null || true
	"${CP:-cp}" -f "${PID_ENV_FILE}" "${RUNTIME_BUILD_DIR}/build_environment"
}

# ==============================================================================
# PHASE 3: BUILDING (Fleet provisioning & readiness synchronization)
# ==============================================================================
phase_building()
{
	status "=== PHASE 3: BUILDING ==="
	BUILD_START_EPOCH="$("${DATE:-date}" +%s)"

	BUILD_CHAIN_TYPE="$("${GREP:-grep}" "^BUILDCHAINTYPE:*" "${BUILD_HOME}/configuration/software.dat" | "${AWK:-awk}" -F':' '{print $NF}')"

	case "${BUILD_CHAIN_TYPE}" in
		standard)
			"${BUILD_HOME}/buildservers/PerformStandardBuildChain.sh"
			;;
		webserver)
			"${BUILD_HOME}/buildservers/BuildWebserver.sh"
			;;
		database)
			"${BUILD_HOME}/buildservers/BuildDatabase.sh"
			;;
		fleet)
			"${BUILD_HOME}/orchestration/ProvisionFleet.sh" "${BUILD_HOME}/configuration/fleet.conf"
			;;
		*)
			status "ERROR: Unknown BUILDCHAINTYPE: ${BUILD_CHAIN_TYPE}"
			exit 1
			;;
	esac
}

# ==============================================================================
# PHASE 4: FINALISING (Post-build cleanup, cron, credentials & runtime summary)
# ==============================================================================
phase_finalising()
{
	status "=== PHASE 4: FINALISING ==="

	"${BUILD_HOME}/buildservers/FinaliseBuildProcessing.sh"
	"${BUILD_HOME}/services/cron/InitialiseCrontabs.sh"

	if [ "$("${HOSTNAME:-hostname}")" != "build-machine" ]
	then
		"${GREP:-grep}" -qE '[[:space:]]build-machine([[:space:]]|$)' /etc/hosts || \
			"${SED:-sed}" -i '/^127.0.0.1/a 127.0.0.1          build-machine' /etc/hosts
		"${HOSTNAMECTL:-hostnamectl}" set-hostname build-machine
	fi

	"${BUILD_HOME}/processing/PostProcessingMessages.sh"

	SERVER_USER="$("${get_variable_value_script}" SERVER_USER)"
	SERVER_USER_PASSWORD="$("${get_variable_value_script}" SERVER_USER_PASSWORD)"

	status "Deployment complete."
	status "SERVER USERNAME : ${SERVER_USER} (${RUNTIME_BUILD_DIR}/credentials/SERVERUSER)"
	status "SERVER PASSWORD : ${SERVER_USER_PASSWORD} (${RUNTIME_BUILD_DIR}/credentials/SERVERUSERPASSWORD)"

	BUILD_END_EPOCH="$("${DATE:-date}" +%s)"
	runtime="$((BUILD_END_EPOCH - BUILD_START_EPOCH))"
	status "Completed at $("${DATE:-date}") in $("${DATE:-date}" -u -d @"${runtime}" +"%T")"

	if [ -e ~/UPDATEDSOFTWARE ] && [ -n "$("${FIND:-find}" ~/UPDATEDSOFTWARE -mmin -20 -print 2>/dev/null || true)" ]
	then
		status "Rebooting build machine to apply software updates"
		"${SLEEP:-sleep}" 5 && "${SHUTDOWN:-shutdown}" -r now
	fi
}

# Execute non-interactive deployment lifecycle
phase_installing
phase_initialising
phase_building
phase_finalising


