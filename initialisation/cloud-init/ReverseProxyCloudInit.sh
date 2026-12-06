#!/bin/sh
#: Name:        ReverseProxyCloudInit.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (ReverseProxyCloudInit.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ReverseProxyCloudInit.sh [options]
#:              ReverseProxyCloudInit.sh [-h|--help]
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
set_application_config_script="${BUILD_HOME}/application/SetApplicationConfig.sh"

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
NO_REVERSE_PROXIES="$("${get_variable_value_script}" NO_REVERSE_PROXIES)"
GIT_BRANCH="$(${GREP} "^GITBRANCH:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $NF}')"

"${CP}" /dev/null ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/autoscaler_configuration_settings.dat
"${CP}" /dev/null ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/reverseproxy_configuration_settings.dat

# source in the environment from the filesystem
set -o allexport
set +e
. ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/build_environment 2>/dev/null
set -e
set +o allexport

#setup the reverseproxy configuration settings
while read param
do
	param1="$(eval ${ECHO} ${param})"
	if [ "${param1}" != "" ]
	then
		"${ECHO}" ${param1} >> ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/reverseproxy_configuration_settings.dat
	fi
done < ${BUILD_HOME}/descriptors/reverseproxy_descriptor.dat

# get the reverseproxy configuration settings zipped up and base64 encoded so that it takes up less space in the cloud-init script which is size limited
reverseproxy_configuration_settings="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/reverseproxy_configuration_settings.dat | ${GZIP} -f | ${BASE64} | ${TR} -d '\n')"

# get the build style settings zipped up and base64 encoded so that it takes up less space in the cloud-init script which is size limited
build_styles_settings="$(${CAT} ${BUILD_HOME}/configuration/software.dat  | ${GREP} -v "^#" | ${GZIP} -f | ${BASE64} | ${TR} -d '\n')"
firewall_port_settings="$(${CAT} ${BUILD_HOME}/configuration/firewall.dat  | ${GREP} -v "^#" | ${GZIP} -f | ${BASE64} | ${TR} -d '\n')"

"${set_application_config_script}"
application_settings="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat  | ${GREP} -v "^#" | ${GZIP} -f | ${BASE64} | ${TR} -d '\n')"

from_snapshot=""
if [ "${BUILD_FROM_SNAPSHOT}" = "1" ]
then
	from_snapshot="-by-snapshot"
fi

# take the packaged cloud-init scripts and make them live ready
"${CP}" ${BUILD_HOME}/services/server/cloud-init/${CLOUDHOST}/reverseproxy${from_snapshot}.yaml ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml

REVERSE_PROXY_WEBSERVER="$("${get_variable_value_script}" REVERSE_PROXY_WEBSERVER)"

if [ "${REVERSE_PROXY_WEBSERVER}" = "NGINX" ]
then
	if [ "$(${GREP} ^NGINX:cloud-init ${BUILD_HOME}/configuration/software.dat)" != "" ]
	then
		"${SED}" -i 's/#XXXXNGINXXXXX//g' ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
	fi
	"${SED}" -i 's/XXXXREVERSEPROXYSERVERXXXX/NGINX/g' ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml

fi

if [ "${REVERSE_PROXY_WEBSERVER}" = "APACHE" ]
then
	if [ "$(${GREP} ^APACHE:cloud-init ${BUILD_HOME}/configuration/software.dat)" != "" ]
	then
		"${SED}" -i 's/#XXXXAPACHEXXXX//g' ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
	fi
	"${SED}" -i 's/XXXXREVERSEPROXYSERVERXXXX/APACHE/g' ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
fi

if [ "${REVERSE_PROXY_WEBSERVER}" = "LIGHTTPD" ]
then
	if [ "$(${GREP} ^LIGHTTPD:cloud-init ${BUILD_HOME}/configuration/software.dat)" != "" ]
	then
		"${SED}" -i 's/#XXXXLIGHTTPDXXXX//g' ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
	fi
	"${SED}" -i 's/XXXXREVERSEPROXYSERVERXXXX/LIGHTTPD/g' ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
fi

#Use our source environment to configure each cloud-init script with "live" data
#/bin/sed -i "s/XXXXPHP_MODULESXXXX/${php_modules_list}/" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
"${SED}" -i "s/XXXXSSH_PORTXXXX/${SSH_PORT}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
"${SED}" -i "s;XXXXTIMEZONEXXXX;${TIMEZONE};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
"${SED}" -i "s;XXXXBUILDSTYLES_SETTINGSXXXX;${build_styles_settings};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
"${SED}" -i "s;XXXXFIREWALL_PORT_SETTINGSXXXX;${firewall_port_settings};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
"${SED}" -i "s;XXXXAPPLICATION_SETTINGSXXXX;${application_settings};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
"${SED}" -i "s/XXXXSERVER_USERXXXX/${SERVER_USER}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
"${SED}" -i "s;XXXXSERVER_USER_PASSWORDXXXX;${SERVER_USER_PASSWORD_HASHED};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
"${SED}" -i "s;XXXXSSH_PUBLIC_KEYXXXX;${SSH_PUBLIC_KEY};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
"${SED}" -i "s;XXXXSSH_PRIVATE_KEYXXXX;${SSH_PRIVATE_KEY_TRIMMED};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
"${SED}" -i "s/XXXXGIT_BRANCHXXXX/${GIT_BRANCH}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
"${SED}" -i "s/XXXXGIT_PROVIDER_DOMAINXXXX/${INFRASTRUCTURE_REPOSITORY_PROVIDER_URL}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
"${SED}" -i "s/XXXXINFRASTRUCTURE_REPOSITORY_OWNERXXXX/${INFRASTRUCTURE_REPOSITORY_OWNER}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
"${SED}" -i "s/XXXXBUILD_IDENTIFIERXXXX/${BUILD_IDENTIFIER}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
"${SED}" -i "s/XXXXALGORITHMXXXX/${ALGORITHM}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
"${SED}" -i "s;XXXXREVERSEPROXY_CONFIGURATIONXXXX;${reverseproxy_configuration_settings};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml

# Our cloud-init scripts should be ready, just give then a quick validate and tell the user if there are any issues
status ""
status "Validating reverse proxy cloud-init script"

if [ "${NO_REVERSE_PROXIES}" != "0" ]
then
	reverseproxy_cloud_init_status="$(${CLOUD_INIT} schema --config-file ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml)"
	status "${reverseproxy_cloud_init_status}"
	if [ "$(${ECHO} ${reverseproxy_cloud_init_status} | ${GREP} 'Invalid')" != "" ]
	then
		status "Invalid reverseproxy cloud-init configuration found. I have to exit"
		"${TOUCH}" /tmp/END_IT_ALL
	fi
fi
