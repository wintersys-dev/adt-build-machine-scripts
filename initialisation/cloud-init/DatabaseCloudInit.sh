#!/bin/sh
#: Name:        DatabaseCloudInit.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (DatabaseCloudInit.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DatabaseCloudInit.sh [options]
#:              DatabaseCloudInit.sh [-h|--help]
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

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

status () {
	"${log_status_messages_script}" "${1}"
}

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"
SERVER_USER="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER)"
SERVER_USER_PASSWORD="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSERPASSWORD)"
SERVER_USER_PASSWORD_HASHED="$(${MKPASSWD} -m sha512crypt ${SERVER_USER_PASSWORD})"
INFRASTRUCTURE_REPOSITORY_OWNER="$("${get_variable_value_script}" INFRASTRUCTURE_REPOSITORY_OWNER)"
INFRASTRUCTURE_REPOSITORY_PROVIDER="$("${get_variable_value_script}" INFRASTRUCTURE_REPOSITORY_PROVIDER)"
INFRASTRUCTURE_REPOSITORY_PROVIDER_URL="$("${get_variable_value_script}" INFRASTRUCTURE_REPOSITORY_PROVIDER_URL)"
SSH_PUBLIC_KEY="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER}.pub)"
SSH_PRIVATE_KEY_TRIMMED="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} | ${GREP} -v '^----' | "${TR}" -d '\n')"
TIMEZONE_CONTINENT="$("${get_variable_value_script}" SERVER_TIMEZONE_CONTINENT)"
TIMEZONE_CITY="$("${get_variable_value_script}" SERVER_TIMEZONE_CITY)"
BUILD_FROM_SNAPSHOT="$("${get_variable_value_script}" BUILD_FROM_SNAPSHOT)"
TIMEZONE="${TIMEZONE_CONTINENT}/${TIMEZONE_CITY}"
SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"
DB_USERNAME="$("${get_variable_value_script}" DB_USERNAME)"
DB_PASSWORD="$("${get_variable_value_script}" DB_PASSWORD)"
GIT_BRANCH="$(${GREP} "^GITBRANCH:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $NF}')"

"${CP}" /dev/null ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/database_configuration_settings.dat

# source in the environment from the filesystem
set -o allexport
set +e
. ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/build_environment 2>/dev/null
set -e
set +o allexport

#setup the database configuration settings
while read param
do
	param1="$(eval ${ECHO} ${param})"
	if [ "${param1}" != "" ]
	then
		"${ECHO}" ${param1} >> ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/database_configuration_settings.dat
	fi
done < ${BUILD_HOME}/descriptors/database_descriptor.dat

# get the database configuration settings zipped up and base64 encoded so that it takes up less space in the cloud-init script which is size limited
database_configuration_settings="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/database_configuration_settings.dat | ${GZIP} -f | ${BASE64} | ${TR} -d '\n')"

# get the build style settings zipped up and base64 encoded so that it takes up less space in the cloud-init script which is size limited
build_styles_settings="$(${CAT} ${BUILD_HOME}/configuration/software.dat  | ${GREP} -v "^#" | ${GZIP} -f | ${BASE64} | ${TR} -d '\n')"
firewall_port_settings="$(${CAT} ${BUILD_HOME}/configuration/firewall.dat  | ${GREP} -v "^#" | ${GZIP} -f | ${BASE64} | ${TR} -d '\n')"

from_snapshot=""
if [ "${BUILD_FROM_SNAPSHOT}" = "1" ]
then
	from_snapshot="-by-snapshot"
fi

# take the packaged cloud-init scripts and make them live ready
"${CP}" ${BUILD_HOME}/services/server/cloud-init/${CLOUDHOST}/database${from_snapshot}.yaml ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml

if [ -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/DBaaS_CERT ]
then
	"${SED}" -i 's/#DBAAS_CERT//g' ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
	dbaas_cert="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/DBaaS_CERT  | ${GZIP} -f | ${BASE64} | ${TR} -d '\n')"
else
	"${SED}" -i '/#DBAAS_CERT/d' ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
fi

#The same technique is used for database installations as is used for webserver installations
DATABASE_INSTALLATION_TYPE="$("${get_variable_value_script}" DATABASE_INSTALLATION_TYPE)"
DATABASE_DBaaS_INSTALLATION_TYPE="$("${get_variable_value_script}" DATABASE_DBaaS_INSTALLATION_TYPE)"

if [ "${DATABASE_INSTALLATION_TYPE}" = "Maria" ]
then
	if [ "$(${GREP} ^MARIADB:cloud-init ${BUILD_HOME}/configuration/software.dat)" != "" ]
	then
		"${SED}" -i 's/#XXXXMARIADB_SERVERXXXX//g' ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
	fi
fi

if [ "$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${GREP} 'MySQL')" != "" ]
then
	if [ "$(${GREP} ^MARIADB:cloud-init ${BUILD_HOME}/configuration/software.dat)" != "" ]
	then
		"${SED}" -i 's/#XXXXMARIADB_CLIENTXXXX//g' ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
	else
		"${SED}" -i 's/#XXXXMYSQL_CLIENTXXXX//g' ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
	fi
fi

if [ "${DATABASE_INSTALLATION_TYPE}" = "Postgres" ]
then
	if [ "$(${GREP} ^POSTGRES:cloud-init ${BUILD_HOME}/configuration/software.dat)" != "" ]
	then
		"${SED}" -i 's/#XXXXPOSTRGESQL_SERVERXXXX//g' ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
	fi
fi

if [ "$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${GREP} 'Postgres')" != "" ]
then
	if [ "$(${GREP} ^POSTGRES:cloud-init ${BUILD_HOME}/configuration/software.dat)" != "" ]
	then
		"${SED}" -i 's/#XXXXPOSTGRES_CLIENTXXXX//g' ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
	fi
fi

#Use our source environment to configure each cloud-init script with "live" data
"${SED}" -i "s/XXXXSSH_PORTXXXX/${SSH_PORT}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
"${SED}" -i "s;XXXXTIMEZONEXXXX;${TIMEZONE};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
"${SED}" -i "s;XXXXBUILDSTYLES_SETTINGSXXXX;${build_styles_settings};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
"${SED}" -i "s;XXXXFIREWALL_PORT_SETTINGSXXXX;${firewall_port_settings};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
"${SED}" -i "s;XXXXDBAAS_CERTXXXX;${dbaas_cert};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
"${SED}" -i "s/XXXXSERVER_USERXXXX/${SERVER_USER}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
"${SED}" -i "s;XXXXSERVER_USER_PASSWORDXXXX;${SERVER_USER_PASSWORD_HASHED};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
"${SED}" -i "s;XXXXSSH_PUBLIC_KEYXXXX;${SSH_PUBLIC_KEY};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
"${SED}" -i "s;XXXXSSH_PRIVATE_KEYXXXX;${SSH_PRIVATE_KEY_TRIMMED};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
"${SED}" -i "s/XXXXGIT_BRANCHXXXX/${GIT_BRANCH}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
"${SED}" -i "s/XXXXGIT_PROVIDER_DOMAINXXXX/${INFRASTRUCTURE_REPOSITORY_PROVIDER_URL}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
"${SED}" -i "s/XXXXINFRASTRUCTURE_REPOSITORY_OWNERXXXX/${INFRASTRUCTURE_REPOSITORY_OWNER}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
"${SED}" -i "s/XXXXBUILD_IDENTIFIERXXXX/${BUILD_IDENTIFIER}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
"${SED}" -i "s/XXXXALGORITHMXXXX/${ALGORITHM}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
"${SED}" -i "s;XXXXDATABASE_CONFIGURATIONXXXX;${database_configuration_settings};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml

# Our cloud-init scripts should be ready, just give then a quick validate and tell the user if there are any issues
status ""
status "Validating database cloud-init script"

database_cloud_init_status="$(${CLOUD_INIT} schema --config-file ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml)"
status "${database_cloud_init_status}"
if [ "$(${ECHO} ${database_cloud_init_status} | ${GREP} 'Invalid')" != "" ]
then
	status "Invalid database cloud-init configuration found. I have to exit"
	"${TOUCH}" /tmp/END_IT_ALL
fi
