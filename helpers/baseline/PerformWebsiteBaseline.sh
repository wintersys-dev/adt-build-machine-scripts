#!/bin/sh
#: Name:        PerformWebsiteBaseline.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (PerformWebsiteBaseline.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       PerformWebsiteBaseline.sh [options]
#:              PerformWebsiteBaseline.sh [-h|--help]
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
BUILD_HOME="$(cat /home/buildhome.dat)"

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
get_server_private_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPrivateIPAddresses.sh"
get_server_public_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPublicIPAddresses.sh"
list_repository_script="${BUILD_HOME}/services/git/ListRepository.sh"

WEB_IP=""

if [ ! -f  ./PerformWebsiteBaseline.sh ]
then
	"${ECHO}" "Sorry, this script has to be run from the ${BUILD_HOME}/helpers/baseline subdirectory"
	exit
fi

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

"${ECHO}" "Which Cloudhost are you using? 1) Digital Ocean 2) Exoscale 3)Linode 4)Vultr. Please Enter the number for your cloudhost"
read response
if [ "${response}" = "1" ]
then
	CLOUDHOST="digitalocean"
elif [ "${response}" = "2" ]
then
	CLOUDHOST="exoscale"
elif [ "${response}" = "3" ]
then
	CLOUDHOST="linode"
elif [ "${response}" = "4" ]
then
	CLOUDHOST="vultr"
else
	"${ECHO}" "Unrecognised  cloudhost. Exiting ...."
	exit
fi

if [ "${CLOUDHOST}" != "$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST)" ]
then
	"${ECHO}" "Your chosen cloudhost provider is different to your active cloudhost provider on this build machine"
	"${ECHO}" "Do you want to set your chosen cloudhost to be the active cloudhost provider (Y|y)"
	read response
	if [ "${response}" = "Y" ] || [ "${response}" = "y" ]
	then
		"${ECHO}" "${CLOUDHOST}" > ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST
	fi
fi

"${ECHO}" "What is the build Identifer for your build?"
"${ECHO}" "You have these builds to choose from: "

"${LS}" ${BUILD_HOME}/runtime/${CLOUDHOST}

"${ECHO}" "Please enter the name of the build of the server you wish to connect with"
read BUILD_IDENTIFIER
"${ECHO}" "${BUILD_IDENTIFIER}" > ${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER

token_to_match="ws-$("${get_variable_value_script}" REGION)-${BUILD_IDENTIFIER}"

if [ -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/VPC-ACTIVE ]
then
	ips="$("${get_server_private_ip_addresses_script}" ${token_to_match})"
else
	ips="$("${get_server_public_ip_addresses_script}" ${token_to_match})"
fi

if [ "$(${ECHO} ${ips} | ${GREP} 'Error')" != "" ]
then
	"${ECHO}" "There doesn't seem to be any webservers running"
	exit
fi

"${ECHO}" "Which webserver would you like to connect to?"
count=1
for ip in ${ips}
do
	"${ECHO}" "${count}:   ${ip}"
	"${ECHO}" "Press Y/N to connect..."
	read response
	if [ "${response}" = "Y" ] || [ "${response}" = "y" ]
	then
		WEB_IP=${ip}
		break
	fi
	count="$((count + 1))"
done

SERVER_USERNAME="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER)"
SERVER_USER_PASSWORD="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSERPASSWORD)"
SUDO="DEBIAN_FRONTEND=noninteractive ${ECHO} ${SERVER_USER_PASSWORD} | ${SUDO} -S "
SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"

extract_config_value_script="/home/${SERVER_USERNAME}/utilities/config/ExtractConfigValue.sh"
create_webroot_baseline_script="/home/${SERVER_USERNAME}/application/baseline/CreateWebrootBaseline.sh"

WEBSERVER_PUBLIC_KEYS="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/webserver_${WEB_IP}keys"

if [ ! -f ${WEBSERVER_PUBLIC_KEYS} ]
then
	"${SSH_KEYSCAN}"  -p ${SSH_PORT} ${WEB_IP} > ${WEBSERVER_PUBLIC_KEYS}
	if [ "$(${CAT} ${WEBSERVER_PUBLIC_KEYS})" = "" ]
	then
		"${SSH_KEYSCAN}" ${WEB_IP} > ${WEBSERVER_PUBLIC_KEYS}
	fi
fi

if [ "$(${CAT} ${WEBSERVER_PUBLIC_KEYS})" = "" ]
then
	"${ECHO}" "Couldn't initiate ssh key scan please try again (make sure the machine is online"
	"${RM}" ${WEBSERVER_PUBLIC_KEYS}
	exit
fi

if [ ! -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/build_environment ]
then
	ALGORITHM="rsa"
else
	ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"
fi

"${ECHO}" ""
"${ECHO}" "############################################"
"${ECHO}" "Your git repository provider is set to:"
"${SSH}" -o ConnectTimeout=10 -o ConnectionAttempts=30 -o UserKnownHostsFile=${WEBSERVER_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${WEB_IP} "${SUDO} "${extract_config_value_script}" 'APPLICATIONREPOSITORYPROVIDER'" 2>/dev/null
"${ECHO}" "Your git repository username is set to:"
"${SSH}" -o ConnectTimeout=10 -o ConnectionAttempts=30 -o UserKnownHostsFile=${WEBSERVER_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${WEB_IP} "${SUDO} "${extract_config_value_script}" 'APPLICATIONREPOSITORYUSERNAME'" 2>/dev/null
"${ECHO}" "Your application is set to:"
"${SSH}" -o ConnectTimeout=10 -o ConnectionAttempts=30 -o UserKnownHostsFile=${WEBSERVER_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${WEB_IP} "${SUDO} "${extract_config_value_script}" 'APPLICATION'" 2>/dev/null
"${ECHO}" "ARE YOU ABSOLUTELY SURE THIS IS CORRECT, UNPREDICTABLE THINGS WILL HAPPEN IF IT ISN'T"
"${ECHO}" "PRESS THE ENTER KEY IF YOU ARE HAPPY"
"${ECHO}" "#############################################"
read x
"${ECHO}" "You must have a repository of name '<identifier>-webroot-sourcecode-baseline' available"
"${ECHO}" "If you haven't got one please create one and then tell me the <identifier> part by entering it below:"
read identifier

if [ "${identifier}" = "" ]
then
	"${ECHO}" "Identifier can't be blank"
	exit
fi

APPLICATION_REPOSITORY_PROVIDER="$("${get_variable_value_script}" APPLICATION_REPOSITORY_PROVIDER)"
APPLICATION_REPOSITORY_USERNAME="$("${get_variable_value_script}" APPLICATION_REPOSITORY_USERNAME)"
APPLICATION_REPOSITORY_TOKEN="$("${get_variable_value_script}" APPLICATION_REPOSITORY_TOKEN)"
APPLICATION_REPOSITORY_OWNER="$("${get_variable_value_script}" APPLICATION_REPOSITORY_OWNER)"
APPLICATION_BASELINE_SOURCECODE_REPOSITORY="${identifier}-webroot-sourcecode-baseline"

"${ECHO}" "OK, ready to create baseline - press enter to confirm"
read x

generated="not ok"

"${SSH}" -o ConnectTimeout=10 -o ConnectionAttempts=30 -o UserKnownHostsFile=${WEBSERVER_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${WEB_IP} "${SUDO} "${create_webroot_baseline_script}" ${identifier}" 2>/dev/null

if [ "$?" = "0" ]
then
	generated="ok"
fi

export REPOSITORY_TOKEN="${APPLICATION_REPOSITORY_TOKEN}"
if [ "$("${list_repository_script}" ${APPLICATION_REPOSITORY_PROVIDER} ${APPLICATION_REPOSITORY_OWNER}  ${APPLICATION_BASELINE_SOURCECODE_REPOSITORY} ${APPLICATION_REPOSITORY_USERNAME})" = "" ]
then
	"${ECHO}" "I am not sure that your baselined repository ${APPLICATION_BASELINE_SOURCECODE_REPOSITORY} generated successfully, please double check using the GUI account for ${APPLICATION_REPOSITORY_USERNAME} on ${APPLICATION_REPOSITORY_PROVIDER}"
else
	if [ "${generated}" = "ok" ]
	then
		"${ECHO}" "As far as I can tell the baseline has been generated maybe go check in the repository you created earlier for the code update"
	else
		"${ECHO}" "I am not entirely sure that a new baseline generated fully/correctly, please check the error logs"
	fi
fi
unset REPOSITORY_TOKEN
