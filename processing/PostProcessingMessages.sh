#!/bin/sh
#: Name:        PostProcessingMessages.sh
#: Purpose:     Not all applications play the same, so if you have some particular post processing messages
#:              and so on that you need to display then you can add them here and they will be displayed
#:              to the user at the end of the build process
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       PostProcessingMessages.sh
#:              PostProcessingMessages.sh [-h|--help]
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

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
get_server_private_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPrivateIPAddresses.sh"
get_server_public_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPublicIPAddresses.sh"

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

status () {
	"${log_status_messages_script}" "${1}" "${2}"
}

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
REGION="$("${get_variable_value_script}" REGION)"
ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
APPLICATION="$("${get_variable_value_script}" APPLICATION)"
APPLICATION_BASELINE_SOURCECODE_REPOSITORY="$("${get_variable_value_script}" APPLICATION_BASELINE_SOURCECODE_REPOSITORY)"
BUILD_ARCHIVE_CHOICE="$("${get_variable_value_script}" BUILD_ARCHIVE_CHOICE)"
DB_PORT="$("${get_variable_value_script}" DB_PORT)"
SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"
WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"
INFRASTRUCTURE_REPOSITORY_OWNER="$("${get_variable_value_script}" INFRASTRUCTURE_REPOSITORY_OWNER)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
DNS_CHOICE="$("${get_variable_value_script}" DNS_CHOICE)"
MULTI_REGION="$("${get_variable_value_script}" MULTI_REGION)"

SERVER_USER="$("${CAT}" "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER")"
SERVER_USER_PASSWORD="$("${CAT}" "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSERPASSWORD")"
SUDO="DEBIAN_FRONTEND=noninteractive ${ECHO} ${SERVER_USER_PASSWORD} | ${SUDO} -S "

BUILD_KEY="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER}"

OPTIONS="-o ConnectTimeout=10 -o ConnectionAttempts=5 -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no "

if [ "${BUILD_MACHINE_VPC}" = "1" ]
then
	ws_ips="$("${get_server_private_ip_addresses_script}" "ws-${REGION}-${BUILD_IDENTIFIER}")"
	db_ip="$("${get_server_private_ip_addresses_script}" "db-${REGION}-${BUILD_IDENTIFIER}")"
else
	ws_ips="$("${get_server_public_ip_addresses_script}" "ws-${REGION}-${BUILD_IDENTIFIER}")"
	db_ip="$("${get_server_public_ip_addresses_script}" "db-${REGION}-${BUILD_IDENTIFIER}")"
fi

status "IMPORTANT" "figlet"

if [ "${BUILD_ARCHIVE_CHOICE}" = "virgin" ]
then
	if [ "$("${GREP}" "^BUILDCHAINTYPE:*" "${BUILD_HOME}/configuration/software.dat" | "${AWK}" -F':' '{print $NF}')" = "standard" ] || [ "$("${GREP}" "^BUILDCHAINTYPE:*" "${BUILD_HOME}/configuration/software.dat" | "${AWK}" -F':' '{print $NF}')" = "database" ]
	then
		if [ "${BUILD_ARCHIVE_CHOICE}" = "virgin" ] && [ "$("${GREP}" "INTERACTIVE_APPLICATION_INSTALL:yes" "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat" | "${AWK}" -F':' '{print $NF}')" != "" ]
		then
			status "###############################################################################################################################"
			status "OK, your are installing interactively I'll be kind and show you one time your ${APPLICATION} database credentials."
			status "Please make a note of them but remember to keep them safe and secret"
			status "You can enter them in the GUI system when you install the application"
			status "###############################################################################################################################"

			status "$("${GREP}" "MANDATORY_INDIVIDUAL_SETTING:" "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat" | "${AWK}" -F':' '{print $NF}' | "${SED}" 's/^MANDATORY_INDIVIDUAL_SETTING://g')"
		fi

		status "########################################################################################################################"
		status "The database public IP address is: $("${get_server_public_ip_addresses_script}" "db-${REGION}-${BUILD_IDENTIFIER}")"
		status "The database private IP address is: $("${get_server_private_ip_addresses_script}" "db-${REGION}-${BUILD_IDENTIFIER}") (try this one first from your application if it timesout, try the public one)"
		status "The database port is ${DB_PORT}"
		status "You can make up your own database prefix but make sure to include the '_' character at the end of your prefix (for example 'dbprefix_')"
		status "#######################################################################################################################"

		if [ "${APPLICATION}" = "joomla" ] && [ "${DB_PORT}" != "3306" ] && [ "${DB_PORT}" != "5432" ]
		then
			status "You are not using the default port for your database"
			status "REMEMBER to tell joomla this by putting the database hostname as ${db_ip}:${DB_PORT} when you enter it in the GUI during the install process"
			status "######################################"
		fi

		if [ "${APPLICATION}" = "wordpress" ] && [ "${DB_PORT}" != "3306" ]
		then
			status "You are not using the default port for your database"
			status "REMEMBER to tell wordpress this by putting the database hostname as ${db_ip}:${DB_PORT} when you enter it in the GUI during the install process"
			status "######################################"
		fi

		if [ "${APPLICATION}" = "joomla" ] && [ "$("${GREP}" "INTERACTIVE_APPLICATION_INSTALL:yes" "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat" | "${AWK}" -F':' '{print $NF}')" != "" ]
		then
			status ""
			status "##################################################################################################"
			status "To complete the installation of joomla please go to https://${WEBSITE_URL}/installation/index.php"
			status "##################################################################################################"
			status ""
		fi
	fi
fi

if [ "${APPLICATION}" = "wordpress" ]
then
	status "========================================================================================================================================="
	status "If you have trouble accessing your new wordpress site, one thing that might be wrong is permalinks within wordpress"
	status "In this case, go to https://${WEBSITE_URL}/wp-admin, login and rebuild permalinks under settings->permalinks"
	status "========================================================================================================================================="
fi

status "#############################BUILD-MACHINE_FIREWALL###############################################################################################"
status "Your build machine is looking for its firewall settings in the bucket: s3://$("${LS}" -l /root/FIREWALL-BUCKET* | "${AWK}" -F':' '{print $NF}')"
status "Please review: https://github.com{INFRASTRUCTURE_REPOSITORY_OWNER}/adt-build-machine-scripts/blob/main/doco/AgileToolkitDeployment/AdjustBuildMachineAccess.md"
status "##################################################################################################################################################"

status "################################IMPORTANT#############################################################################################"
status "REMEMBER TO CONSULT: "
status "    ${BUILD_HOME}/doco/AgileToolkitDeployment/ApplicationConfigurationUpdate.md"
status "FOR HOW TO PERFORM APPLICATION CONFIGURATION UPDATES WITH THIS TOOLKIT"
status "################################IMPORTANT#############################################################################################"
