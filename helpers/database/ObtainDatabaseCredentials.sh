#!/bin/sh
#: Name:        ObtainDatabaseCredentials.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (ObtainDatabaseCredentials.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ObtainDatabaseCredentials.sh [options]
#:              ObtainDatabaseCredentials.sh [-h|--help]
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
get_server_public_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPublicIPAddresses.sh"
get_server_private_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPrivateIPAddresses.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
REGION="$("${get_variable_value_script}" REGION)"
DB_PORT="$("${get_variable_value_script}" DB_PORT)"
APPLICATION="$("${get_variable_value_script}" APPLICATION)"
tls_suffix=""

"${ECHO}" "What is the build identifier you want to obtain database credentials for?"
"${ECHO}" "You have these builds to choose from: "

"${LS}" ${BUILD_HOME}/runtime/${CLOUDHOST}

if [ "${1}" != "" ]
then
	BUILD_IDENTIFIER="${1}"
else
	"${ECHO}" "Please enter the name of the build of the server you wish to connect with"
	read BUILD_IDENTIFIER
fi

if [ "${APPLICATION}" = "ossn" ]
then
	tls_suffix="_notls"
fi

"${ECHO}" "######################################################################################################################################################"
"${ECHO}" "The database public IP address is: $("${get_server_public_ip_addresses_script}" "db-${REGION}-${BUILD_IDENTIFIER}")"
"${ECHO}" "The database private IP address is: $("${get_server_private_ip_addresses_script}" "db-${REGION}-${BUILD_IDENTIFIER}") (try this one first from your application if it timesout, try the public one)"
"${ECHO}" "The database port is ${DB_PORT}"

if [ -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/build_environment ]
then
	"${GREP}" "^DB_NAME" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/build_environment | "${SED}" 's/DB_NAME=/Database name: /'
	"${GREP}" "^DB_PASSWORD" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/build_environment | "${SED}" 's/DB_PASSWORD=/Database password: /'
	"${GREP}" "^DB_USERNAME" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/build_environment | "${SED}" -e 's/DB_USERNAME=/Database username: /' -e 's/$/'${tls_suffix}'/'
else
	"${ECHO}" "Database credentials not available"
fi

"${ECHO}" "######################################################################################################################################################"
