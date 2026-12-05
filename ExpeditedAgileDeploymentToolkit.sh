#!/bin/sh
#: Name:        ExpeditedAgileDeploymentToolkit.sh
#: Purpose:     This is the main script that is called every time there is a build happening using
#:              the Agile Deployment Toolkit
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ExpeditedAgileDeploymentToolkit.sh [cloudhost] [buildos] [selected_template] [build_identifier]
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
set -e
#set -x

log_initial_status_messages_script="${BUILD_HOME}/helpers/services/LogInitialStatusMessages.sh"
log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
is_hardcore_build_script="${BUILD_HOME}/helpers/services/IsHardcoreBuild.sh"
get_build_machine_ip_script="${BUILD_HOME}/helpers/services/GetBuildMachineIP.sh"
initialise_long_lasting_connection_script="${BUILD_HOME}/initialisation/InitialiseLongLastingConnection.sh"
install_core_software_script="${BUILD_HOME}/installation/InstallCoreSoftware.sh"
select_cloudhost_script="${BUILD_HOME}/selection/SelectCloudhost.sh"
install_cloudhost_tools_script="${BUILD_HOME}/installation/InstallCloudhostTools.sh"
initialise_private_networking_script="${BUILD_HOME}/initialisation/InitialisePrivateNetworking.sh"
initialise_compatibility_checks_script="${BUILD_HOME}/initialisation/InitialiseCompatibilityChecks.sh"
select_build_identifier_script="${BUILD_HOME}/selection/SelectBuildIdentifier.sh"
log_script="${BUILD_HOME}/Log.sh"
configure_template_script="${BUILD_HOME}/templatedconfigurations/ConfigureTemplate.sh"
initialise_directory_structure_script="${BUILD_HOME}/initialisation/InitialiseDirectoryStructure.sh"
initialise_cloudhost_config_script="${BUILD_HOME}/initialisation/InitialiseCloudhostConfig.sh"
select_smtp_settings_script="${BUILD_HOME}/selection/SelectSMTPSettings.sh"
initialise_server_user_credentials_script="${BUILD_HOME}/initialisation/InitialiseServerUserCredentials.sh"
initialise_datastore_config_script="${BUILD_HOME}/services/datastore/InitialiseDatastoreConfig.sh"
initialise_snapshots_script="${BUILD_HOME}/initialisation/InitialiseSnapshots.sh"
initialise_unique_config_datastore_script="${BUILD_HOME}/initialisation/InitialiseUniqueConfigDatastore.sh"
pre_flight_checks_script="${BUILD_HOME}/initialisation/PreFlightChecks.sh"
check_build_machine_vpc_script="${BUILD_HOME}/services/server/CheckBuildMachineVPC.sh"
pre_processing_messages_script="${BUILD_HOME}/processing/PreProcessingMessages.sh"
interrogate_application_type_script="${BUILD_HOME}/application/InterrogateApplicationType.sh"
check_for_assets_overwrite_script="${BUILD_HOME}/application/CheckForAssetsOverwrite.sh"
initialise_security_keys_script="${BUILD_HOME}/initialisation/InitialiseSecurityKeys.sh"
initialise_scaling_profile_script="${BUILD_HOME}/initialisation/InitialiseScalingProfile.sh"
provision_d_baa_s_script="${BUILD_HOME}/services/dbaas/ProvisionDBaaS.sh"
adjust_d_baa_s_firewall_script="${BUILD_HOME}/services/dbaas/AdjustDBaaSFirewall.sh"
initialise_cloud_init_script="${BUILD_HOME}/initialisation/InitialiseCloudInit.sh"
initialise_new_ssl_certificate_script="${BUILD_HOME}/initialisation/InitialiseNewSSLCertificate.sh"
perform_standard_build_chain_script="${BUILD_HOME}/buildservers/PerformStandardBuildChain.sh"
build_webserver_script="${BUILD_HOME}/buildservers/BuildWebserver.sh"
build_database_script="${BUILD_HOME}/buildservers/BuildDatabase.sh"
adjust_build_machine_firewall_script="${BUILD_HOME}/services/security/firewall/AdjustBuildMachineFirewall.sh"
finalise_build_processing_script="${BUILD_HOME}/buildservers/FinaliseBuildProcessing.sh"
initialise_crontabs_script="${BUILD_HOME}/services/cron/InitialiseCrontabs.sh"
post_processing_messages_script="${BUILD_HOME}/processing/PostProcessingMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

script_dir="$(CDPATH= cd -P -- "$(dirname -- "$0")" && pwd -P)"
current_dir="$(pwd -P)"

if [ "${script_dir}" = "${current_dir}" ]
then
	BUILD_HOME="$(pwd)"
	echo "${BUILD_HOME}" > /home/buildhome.dat
else
	echo "This script needs to be run from the directory it is in which is ${script_dir}. The directory you are running it from is ${current_dir}."
	exit 1
fi

[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

end_it_all() {
	cwd="$("${PWD}")"

	if [ -f /tmp/END_IT_ALL ]
	then
		"${RM}" /tmp/END_IT_ALL
	fi

	if [ -f /tmp/END_IT_ALL_USER ]
	then
		"${RM}" /tmp/END_IT_ALL_USER
	fi

	while [ 1 ]
	do
		"${SLEEP}" 1
		if [ -f /tmp/END_IT_ALL ]
		then
			cd "${cwd}"
			"${ECHO}" ""
			"${ECHO}" "----------------------------------------------------------"
			"${ECHO}" "FAILURE INDUCED TERMINATION PLEASE CHECK THE ERROR LOGS"
			"${ECHO}" "----------------------------------------------------------"
			"${ECHO}" ""
		elif [ -f /tmp/END_IT_ALL_USER ]
		then
			cd "${cwd}"
			"${ECHO}" ""
			"${ECHO}" "----------------------------------------------------------"
			"${ECHO}" "USER INITIATED TERMINATION ... please wait"
			"${ECHO}" "----------------------------------------------------------"
			"${ECHO}" ""
		fi

		if [ -f /tmp/END_IT_ALL ] || [ -f /tmp/END_IT_ALL_USER ]
		then
			if [ -f /tmp/END_IT_ALL ]
			then
				"${RM}" /tmp/END_IT_ALL
			fi

			if [ -f /tmp/END_IT_ALL_USER ]
			then
				"${RM}" /tmp/END_IT_ALL_USER
			fi

			"${KILL}" 0
		fi
	done
}

end_it_all &

trap '"${SLEEP}" 2; "${PWD}"' EXIT
trap '"${TOUCH}" /tmp/END_IT_ALL_USER; exit' INT

if [ ! -d /root/logs ]
then
	"${MKDIR}" -p /root/logs
fi

initial_status () {
	"${log_initial_status_messages_script}" "${1}"
}

status () {
	"${log_status_messages_script}" "${1}" "${2}"
}

out_file="/root/logs/initial_build_output_stream.log"
err_file="/root/logs/initial_build_error_stream.log"

exec 1>>"${out_file}"
exec 2>>"${err_file}"
if [ "${1}" != "" ] && [ "${2}" != "" ] && [ "${3}" != "" ] && [ "${4}" != "" ]
then
	HARDCORE="1"
	PARAMETERS="1"
	CLOUDHOST="$1"
	BUILDOS="$2"
	SELECTED_TEMPLATE="$3"
	BUILD_IDENTIFIER="$4"
	shift 4

	if [ "$("${ECHO}" "digitalocean exoscale linode vultr" | "${GREP}" "${CLOUDHOST}")" = "" ]
	then
		initial_status "Unknown cloudhost passed as a parameter"
		exit
	fi

	if [ "$("${ECHO}" "ubuntu debian" | "${GREP}" "${BUILDOS}")" = "" ]
	then
		initial_status "Unknown build os passed as a parameter"
		exit
	fi

	if [ "$("${ECHO}" "1 2 3" | "${GREP}" "${SELECTED_TEMPLATE}")" = "" ]
	then
		initial_status "Unknown template passed as a parameter"
		exit
	fi
fi

export PUBLIC_KEY_NAME="AGILE_TOOLKIT_PUBLIC_KEY"

if [ "${HARDCORE}" = "1" ]
then
	"${TOUCH}" /root/HARDCORE
else
	if [ -f /root/HARDCORE ]
	then
		"${RM}" /root/HARDCORE
	fi
fi

if [ "${PARAMETERS}" = "1" ]
then
	"${TOUCH}" /root/PARAMETER
else
	if [ -f /root/PARAMETER ]
	then
		"${RM}" /root/PARAMETER
	fi
fi

if [ "$("${is_hardcore_build_script}")" != "1" ]
then
	initial_status "Press <enter> to acknowledge"
	read x
fi

export USER="$("${WHOAMI}")"
"${CHMOD}" -R 700 "${BUILD_HOME}/."

export BUILD_MACHINE_IP="$("${get_build_machine_ip_script}")"

if [ ! -d "${BUILD_HOME}/runtime" ]
then
	"${MKDIR}" "${BUILD_HOME}/runtime"
fi

status "##################################################################################################################################"
status "WARNING, ONLY RUN THIS ON A DEDICATED MACHINE IT WILL INSTALL SOFTWARE AND MAKE MACHINE CHANGES THAT YOU MAY NOT WANT ON YOUR"
status "DAY TO DAY LAPTOP. YOU CAN RUN THIS FROM A DEDICATED VPS MACHINE OR POSSIBLY FROM A DEDICATED LINUX DISTRO FROM A PERSISTENT"
status "USB WHICH YOU CARRY AROUND AS YOUR DEPLOYMENT IMAGE"
status "##################################################################################################################################"
status "Build Machine IP Address has been found as: ${BUILD_MACHINE_IP}"
status "##################################################################################################################################"
status "PRESS ENTER KEY TO CONTINUE"

if [ "$("${is_hardcore_build_script}")" != "1" ]
then
	read x
fi

if [ "${BUILDOS}" = "" ]
then
	export BUILDOS="$("${CAT}" /etc/issue | "${TR}" '[:upper:]' '[:lower:]' | "${EGREP}" -o '(ubuntu|debian)')"
fi

"${initialise_long_lasting_connection_script}"
"${install_core_software_script}" "${BUILDOS}"

software_updated="0"

if [ "$("${FIND}" ~/UPDATEDSOFTWARE -mmin -20 -print)" != "" ]
then
	software_updated="1"
fi

if [ "$("${is_hardcore_build_script}")" != "1" ]
then
	"${select_cloudhost_script}" "${BUILDOS}"
	CLOUDHOST="$("${CAT}" "${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST")"
else
	"${install_cloudhost_tools_script}" "${CLOUDHOST}" "${BUILDOS}"
	"${ECHO}" "${CLOUDHOST}" > "${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST"
fi

"${initialise_private_networking_script}" "${CLOUDHOST}"
"${initialise_compatibility_checks_script}"
"${select_build_identifier_script}"

if [ "$("${is_hardcore_build_script}")" != "1" ]
then
	BUILD_IDENTIFIER="$("${CAT}" "${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER")"
fi

if [ ! -d "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs" ]
then
	"${MKDIR}" -p "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs"
fi

out_file="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/build_output_stream.log"
err_file="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/build_error_stream.log"
status_file="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/build_status_stream.log"

archive_date="$("${DATE}" "+%H:%M")"
if [ -f "${out_file}" ] && [ -f "${err_file}" ] && [ -f "${status_file}" ]
then
	"${MKDIR}" -p "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/archive/${archive_date}"
	archive_dir="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/archive/${archive_date}"
	"${MV}" "${out_file}" "${err_file}" "${status_file}" "${archive_dir}"
fi

exec 1>>"${out_file}"
exec 2>>"${err_file}"

status "The main output log file is located at ${out_file}"
status "The main error log file is located at ${err_file}"
status "The custom status log file is located at ${status_file}"
status "To refer to the logs you can run the script "${log_script}""
status "Press <enter> to acknowledge"

if [ "$("${is_hardcore_build_script}")" != "1" ] || [ -f /root/PARAMETER ]
then
	if [ "$("${is_hardcore_build_script}")" != "1" ]
	then
		read x
	fi
	if [ -f /root/PARAMETER ]
	then
		"${ENV}" > "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/build_environment" 2>/dev/null
	fi
	"${configure_template_script}" "${CLOUDHOST}" "${BUILD_IDENTIFIER}" "${SELECTED_TEMPLATE}"
	template_name="$("${CAT}" "${BUILD_HOME}/runtime/current_template_name")"
	. "${template_name}"
	"${ECHO}" "${BUILD_IDENTIFIER}" > "${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER"
else
	"${ECHO}" "${BUILD_IDENTIFIER}" > "${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER"
fi

for port_file in "${BUILD_HOME}/runtime/BUILDMACHINEPORT:"*
do
	if [ -f "${port_file}" ]
	then
		"${RM}" ${port_file}
		break
	fi
done

"${TOUCH}" "${BUILD_HOME}/runtime/BUILDMACHINEPORT:${SSH_PORT}"

export WEBSITE_DISPLAY_NAME="$("${ECHO}" "${WEBSITE_DISPLAY_NAME}" | "${SED}" "s/\'//g" | "${SED}" 's/ /_/g')"
"${initialise_directory_structure_script}" "${CLOUDHOST}" "${BUILD_IDENTIFIER}"

"${ENV}" > "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/build_environment" 2>/dev/null
"${initialise_cloudhost_config_script}"
"${select_smtp_settings_script}"
"${initialise_server_user_credentials_script}"
"${initialise_datastore_config_script}"

if [ "${BUILD_FROM_SNAPSHOT}" = "1" ]
then
	export SNAPSHOT_ID="$("${initialise_snapshots_script}")"
	"${ENV}" > "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/build_environment" 2>/dev/null
fi

"${initialise_unique_config_datastore_script}"
"${pre_flight_checks_script}"

if [ "${BUILD_MACHINE_VPC}" = "1" ]
then
	status "Checking for your build machine VPC network"
	"${check_build_machine_vpc_script}" "${BUILD_MACHINE_IP}"
	if [ $? = 1 ]
	then
		status "It looks like the build machine (${server_name}) is not attached to a VPC when BUILD_MACHINE_VPC=1"
		status "Will have to exit (change BUILD_MACHINE_VPC if necessary in your template)"
		exit
	else
		status "Have successfully verified the presence of a usable VPC network on your build machine"
	fi
	"${MKDIR}" -p "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}"
	"${TOUCH}" "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/VPC-ACTIVE"
else
	if [ -f "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/VPC-ACTIVE" ]
	then
		"${RM}" "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/VPC-ACTIVE"
	fi
fi

"${pre_processing_messages_script}"

if [ "${BUILD_ARCHIVE_CHOICE}" != "virgin" ]
then
	status ""
	status ""
	status "#############################################################"
	status "Interrogating to see what Application you are running, if any"
	status "#############################################################"
	"${interrogate_application_type_script}"
	if [ "$?" != "0" ]
	then
		status "Application interrogation failed"
		exit
	fi
	if [ "${BUILD_ARCHIVE_CHOICE}" = "baseline" ]
	then
		"${check_for_assets_overwrite_script}"
	fi
fi

if [ "${BUILD_FROM_SNAPSHOT}" != "1" ]
then
	"${initialise_security_keys_script}"
fi

"${initialise_scaling_profile_script}"
"${provision_d_baa_s_script}"
if [ $? != 0 ]
then
	status "Error, DBaaS instance did not provision correctly, please investigate"
	exit 1
fi

"${adjust_d_baa_s_firewall_script}"
"${initialise_cloud_init_script}"

if [ "${NO_AUTHENTICATORS}" != "0" ]
then
	"${initialise_new_ssl_certificate_script}" "yes"
	if [ "$?" != 0 ]
	then
		status "Failed to initialise SSL Certificate"
		exit 1
	fi
fi

"${initialise_new_ssl_certificate_script}" "no"
if [ "$?" != 0 ]
then
	status "Failed to initialise SSL Certificate"
	exit 1
fi

if [ "$("${is_hardcore_build_script}")" != "1" ]
then
	status ""
	status "####FIREWALL ATTENTION NOTICE######"
	status "Your firewalling system is configured as follows:"
	status ""
	status "$("${GREP}" -v '^#' "${BUILD_HOME}/configuration/firewall.dat")"
	status ""
	status "If your firewall is not set correctly the connection to your webserver/reverse proxy will timeout"
	status "If you are sure this configuration is what you want press <enter> otherwise you can modify the file ${BUILD_HOME}/configuration/firewall.dat"
	read x
fi

if [ "$("${is_hardcore_build_script}")" != "1" ]
then
	status ""
	status "#######################################################################################################################"
	status "Are you happy for the build to proceed? Pressing <enter> now will initiate the process of building your server machines"
	status "#######################################################################################################################"
	read x
fi

start="$("${DATE}" +%s)"

status ""
status ""
status ""
status "Starting..." "figlet"
status "##############################################################################################" "green"
status "OK, about to begin building your deployment........" "green"
status "##############################################################################################" "green"
status ""
status ""
status ""

if [ "$("${GREP}" "^BUILDCHAINTYPE:*" "${BUILD_HOME}/configuration/software.dat" | "${AWK}" -F':' '{print $NF}')" = "standard" ]
then
	"${perform_standard_build_chain_script}"
fi

if [ "$("${GREP}" "^BUILDCHAINTYPE:*" "${BUILD_HOME}/configuration/software.dat" | "${AWK}" -F':' '{print $NF}')" = "webserver" ]
then
	"${build_webserver_script}"
fi

if [ "$("${GREP}" "^BUILDCHAINTYPE:*" "${BUILD_HOME}/configuration/software.dat" | "${AWK}" -F':' '{print $NF}')" = "database" ]
then
	"${build_database_script}"
fi

"${adjust_build_machine_firewall_script}"
"${finalise_build_processing_script}"

if [ ! -f "${BUILD_HOME}/runtime/BUILDING_ON_LAPTOP" ]
then
	"${initialise_crontabs_script}"

	if [ "$("${HOSTNAME}")" != "build-machine" ]
	then
		"${SED}" -i '/^127.0.0.1/a 127.0.0.1          build-machine' /etc/hosts
		"${HOSTNAMECTL}" set-hostname build-machine
	fi
fi

"${post_processing_messages_script}"

SERVER_USER="$("${get_variable_value_script}" SERVER_USER)"
SERVER_USER_PASSWORD="$("${get_variable_value_script}" SERVER_USER_PASSWORD)"

status ""
status "###################################################################################################################"
status "IMPORTANT, THE USERNAME FOR YOUR SERVERS IS: ${SERVER_USER}"
status "THE PASSWORD FOR YOUR SERVERS IS: ${SERVER_USER_PASSWORD}"
status "CONSIDER ANY COMPROMISE OF THESE CREDENTIALS AS POTENTIALLY GIVING ROOT ACCESS TO YOUR SERVERS. KEEP THEM VERY SECURE"
status "A COPY OF THESE CREDENTIALS IS STORED IN:"
status "SERVER USERNAME :  ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER"
status "SERVER PASSWORD :  ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSERPASSWORD"
status "###################################################################################################################"
status "That should be your application built and online."
status "OK, have fun with it...."

end="$("${DATE}" +%s)"
runtime="$((end - start))"
status "This script completed at $("${DATE}") and took $("${DATE}" -u -d @"${runtime}" +"%T") to complete"

trap - EXIT INT

if [ "${software_updated}" = "1" ]
then
	status "Shutting down and rebooting as there has been a software update that requires a reboot"
	"${SLEEP}" 5 && "${SHUTDOWN}" -r now
fi
