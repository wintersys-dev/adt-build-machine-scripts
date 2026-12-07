#!/bin/sh
#: Name:        PerformWebsiteBackup.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (PerformWebsiteBackup.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       PerformWebsiteBackup.sh [options]
#:              PerformWebsiteBackup.sh [-h|--help]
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
get_server_private_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPrivateIPAddresses.sh"
get_server_public_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPublicIPAddresses.sh"
list_from_datastore_script="${BUILD_HOME}/services/datastore/operations/ListFromDatastore.sh"
get_from_datastore_script="${BUILD_HOME}/services/datastore/operations/GetFromDatastore.sh"

WEB_IP=""

if [ ! -f  ./PerformWebsiteBackup.sh ]
then
	"${ECHO}" "Sorry, this script has to be run from the ${BUILD_HOME}/helpers/backup subdirectory"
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

if [ "${CLOUDHOST}" = "vultr" ]
then
	export VULTR_API_KEY="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/TOKEN)"
fi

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

"${ECHO}" "Which periodicity of backup do you want to make, 1) HOURLY 2)DAILY 3) WEEKLY 4)MONTHLY 5)BIMONTHLY 6)MANUAL 7)ALL"
"${ECHO}" "Please enter one of 1,2,3,4,5,6,7"
read periodicity

while [ "$(${ECHO} '1 2 3 4 5 6 7' | "${GREP}" ${periodicity})" = "" ]
do
	"${ECHO}" "Sorry, that's not a valid selection, please try again"
	read periodicity
done

if [ "${periodicity}" = "1" ]
then
	periodicity="HOURLY"
fi

if [ "${periodicity}" = "2" ]
then
	periodicity="DAILY"
fi

if [ "${periodicity}" = "3" ]
then
	periodicity="WEEKLY"
fi

if [ "${periodicity}" = "4" ]
then
	periodicity="MONTHLY"
fi

if [ "${periodicity}" = "5" ]
then
	periodicity="BIMONTHLY"
fi

if [ "${periodicity}" = "6" ]
then
	periodicity="MANUAL"
	if [ ! -d ${BUILD_HOME}/manualbackups ]
	then
		"${MKDIR}" -p ${BUILD_HOME}/manualbackups/backup.$$
		"${MV}" ${BUILD_HOME}/manualbackups/* ${BUILD_HOME}/manualbackups/backup.$$
	fi
fi

if [ "${periodicity}" = "7" ]
then
	periodicity="HOURLY DAILY WEEKLY MONTHLY BIMONTHLY"
fi

SERVER_USERNAME="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER)"
SERVER_USER_PASSWORD="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSERPASSWORD)"
SUDO="DEBIAN_FRONTEND=noninteractive ${ECHO} ${SERVER_USER_PASSWORD} | ${SUDO} -S "
SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"

extract_config_value_script="/home/${SERVER_USERNAME}/utilities/config/ExtractConfigValue.sh"
backup_script="/home/${SERVER_USERNAME}/application/backup/Backup.sh"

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

if [ ! -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/build_environment ]
then
	ALGORITHM="rsa"
else
	ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"
fi

build_identifier="$(${SSH} -o ConnectTimeout=10 -o ConnectionAttempts=30 -o UserKnownHostsFile=${WEBSERVER_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${WEB_IP} "${SUDO} "${extract_config_value_script}" 'BUILDIDENTIFIER'" 2>/dev/null)"
"${ECHO}" "Build identifier is set to: ${build_identifier}"
"${ECHO}" "OK, ready to create backup - press enter to confirm"
read x

for period in ${periodicity}
do
	"${ECHO}" "Making backup for ${period} periodicity"
	"${SLEEP}" 5
	"${SSH}" -o ConnectTimeout=10 -o ConnectionAttempts=30 -o UserKnownHostsFile=${WEBSERVER_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${WEB_IP} "${SUDO} "${backup_script}" ${period} build-machine 10" 2>/dev/null
done

"${ECHO}" "Your most up to date ${periodicity} webroot backup is:"

"${list_from_datastore_script}" "backup-webroot" "root" $("${ECHO}" ${periodicity} | "${TR}" '[:upper:]' '[:lower:]') | "${HEAD}" -1

if [ "${period}" = "MANUAL" ]
then
	date="$(${DATE} | ${SED} 's/ //g')-web"
	"${MKDIR}" -p ${BUILD_HOME}/manualbackups/${date}
	WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"
	backup_name="applicationsourcecode.tar.gz"
	"${get_from_datastore_script}" "backup-webroot" "${backup_name}" "${BUILD_HOME}/manualbackups/${date}" "hourly"

	if [ -f ${BUILD_HOME}/manualbackups/${date}/${backup_name} ]
	then
		"${ECHO}" "Manual Backup stored at: ${BUILD_HOME}/manualbackups/${date}/${backup_name}"
	fi
fi
