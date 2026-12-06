#!/bin/sh
#: Name:        SetApplicationConfig.sh
#: Purpose:     This will set the application configuration for use by the webservers
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       SetApplicationConfig.sh [options]
#:              SetApplicationConfig.sh [-h|--help]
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

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"


get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
REGION="$("${get_variable_value_script}" REGION)"
APPLICATION="$("${get_variable_value_script}" APPLICATION)"
BUILD_ARCHIVE_CHOICE="$("${get_variable_value_script}" BUILD_ARCHIVE_CHOICE)"
DB_USERNAME="$("${get_variable_value_script}" 'DB_USERNAME')"
DB_PASSWORD="$("${get_variable_value_script}" 'DB_PASSWORD')"
DB_NAME="$("${get_variable_value_script}" 'DB_NAME')"
DB_PORT="$("${get_variable_value_script}" 'DB_PORT')"
DB_IDENTIFIER="$("${get_variable_value_script}" 'DB_IDENTIFIER')"
DATABASE_INSTALLATION_TYPE="$("${get_variable_value_script}" DATABASE_INSTALLATION_TYPE)"

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
set_variable_value_script="${BUILD_HOME}/helpers/services/SetVariableValue.sh"
get_server_public_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPublicIPAddresses.sh"
get_server_private_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPrivateIPAddresses.sh"
set_application_config_script="${BUILD_HOME}/application/php/cms/${APPLICATION}/SetApplicationConfig.sh"
set_application_config_script_2="${BUILD_HOME}/application/php/3rd-party/${APPLICATION}/SetApplicationConfig.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

status () {
	"${log_status_messages_script}" "${1}" "${2}"
}

if [ -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat ]
then
	exit
fi

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
REGION="$("${get_variable_value_script}" REGION)"
APPLICATION="$("${get_variable_value_script}" APPLICATION)"
BUILD_ARCHIVE_CHOICE="$("${get_variable_value_script}" BUILD_ARCHIVE_CHOICE)"
DB_USERNAME="$("${get_variable_value_script}" 'DB_USERNAME')"
DB_PASSWORD="$("${get_variable_value_script}" 'DB_PASSWORD')"
DB_NAME="$("${get_variable_value_script}" 'DB_NAME')"
DB_PORT="$("${get_variable_value_script}" 'DB_PORT')"
DB_IDENTIFIER="$("${get_variable_value_script}" 'DB_IDENTIFIER')"
DATABASE_INSTALLATION_TYPE="$("${get_variable_value_script}" DATABASE_INSTALLATION_TYPE)"

if [ "${DB_IDENTIFIER}" = "" ] && [ "${DATABASE_INSTALLATION_TYPE}" = "DBaaS" ]
then
	DBaaS_PUBLIC_ENDPOINT="$("${get_variable_value_script}" DBAAS_PUBLIC_ENDPOINT)"
	if [ "${DBaaS_PUBLIC_ENDPOINT}" != "" ]
	then
		DB_IDENTIFIER="${DBaaS_PUBLIC_ENDPOINT}"
		"${set_variable_value_script}" "DB_IDENTIFIER=${DB_IDENTIFIER}"
	fi
fi

if [ "$(${ECHO} ${DB_USERNAME} | ${GREP} ':::')" != "" ]
then
	DB_USERNAME="$(${ECHO} ${DB_USERNAME} | ${SED} 's/:::/ /g' | "${AWK}" '{print $NF}')"
fi

if [ "$(${ECHO} ${DB_PASSWORD} | ${GREP} ':::')" != "" ]
then
	DB_PASSWORD="$(${ECHO} ${DB_PASSWORD} | ${SED} 's/:::/ /g' | "${AWK}" '{print $NF}')"
fi

#if ( [ "$(${BUILD_HOME}/helpers/services/IsHardcoreBuild.sh)" = "1" ] )
#then
if [ "${BUILD_ARCHIVE_CHOICE}" = "virgin" ] && [ "$(${GREP} "INTERACTIVE_APPLICATION_INSTALL:yes" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat | ${AWK} -F':' '{print $NF}')" != "" ]
then
	status "You are making an interactive virgin installation so I will show you your system credentials that you can enter into the GUI"
	status "Database name: ${DB_NAME}"
	status "Database username: ${DB_USERNAME}"
	status "Database password: ${DB_PASSWORD}"
	status "The database public IP address is: $("${get_server_public_ip_addresses_script}" "db-${REGION}-${BUILD_IDENTIFIER}")"
	status "The database private IP address is: $("${get_server_private_ip_addresses_script}" "db-${REGION}-${BUILD_IDENTIFIER}") (try this one first from your application if it timesout, try the public one)"
	status "The database port is ${DB_PORT}"
fi
#else
#	if ( [ "${BUILD_ARCHIVE_CHOICE}" = "virgin" ] )
#	then
#		/bin/echo "Database name: ${DB_NAME}" >&3
#		/bin/echo "Database username: ${DB_USERNAME}" >&3
#		/bin/echo "Database password: ${DB_PASSWORD}" >&3
#	fi
#fi

if [ -d ${BUILD_HOME}/application/php/cms/${APPLICATION} ]
then
	. "${set_application_config_script}"
elif [ -d ${BUILD_HOME}/application/php/3rd-party/${APPLICATION} ]
then
	. "${set_application_config_script_2}"
fi
