#!/bin/sh
#: Name:        GenerateLocalBackups.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (GenerateLocalBackups.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       GenerateLocalBackups.sh [options]
#:              GenerateLocalBackups.sh [-h|--help]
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

WEB_IP=""
if [ ! -f  ./GenerateLocalBackups.sh ]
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

"${ECHO}" "What is the build Identifer for your build?"
"${ECHO}" "You have these builds to choose from: "

"${LS}" ${BUILD_HOME}/runtime/${CLOUDHOST}

"${ECHO}" "Please enter the name of the build of the server you wish to connect with"
read BUILD_IDENTIFIER

if [ "${CLOUDHOST}" = "vultr" ]
then
	export VULTR_API_KEY="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/TOKEN)"
fi

token_to_match="ws-$("${get_variable_value_script}" REGION)-${BUILD_IDENTIFIER}"
"${ECHO}" "${BUILD_IDENTIFIER}" > ${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER

if [ -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/VPC-ACTIVE ]
then
	ips="$("${get_server_private_ip_addresses_script}" ${token_to_match})"
else
	ips="$("${get_server_public_ip_addresses_script}" ${token_to_match})"
fi

if [ "$(${ECHO} ${ips} | ${GREP} 'Error')" = "" ]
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

if [ ! -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/build_environment ]
then
	ALGORITHM="rsa"
else
	ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"
fi

SERVER_USERNAME="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER)"
SERVER_USER_PASSWORD="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSERPASSWORD)"
SUDO="DEBIAN_FRONTEND=noninteractive ${ECHO} ${SERVER_USER_PASSWORD} | ${SUDO} -S "
SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"

bundle_sourcecode_by_application_script="/home/${SERVER_USERNAME}/application/processing/BundleSourcecodeByApplication.sh"
backup_database_script="/home/${SERVER_USERNAME}/services/git/utilities/BackupDatabase.sh"

"${SSH_KEYGEN}" -f "${HOME}/.ssh/known_hosts" -R [${WEB_IP}]:${SSH_PORT} 2>/dev/null

timestamp="$(${DATE} | ${SED} 's/ //g')"

if [ ! -d ${BUILD_HOME}/localbackups/${timestamp} ]
then
	"${MKDIR}" -p ${BUILD_HOME}/localbackups/${timestamp}
fi

WEBSERVER_PUBLIC_KEYS="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/webserver_${WEB_IP}-keys"

if [ ! -f ${WEBSERVER_PUBLIC_KEYS} ]
then
	"${SSH_KEYSCAN}"  -p ${SSH_PORT} ${WEB_IP} > ${WEBSERVER_PUBLIC_KEYS}
fi

if [ "$(${CAT} ${WEBSERVER_PUBLIC_KEYS})" = "" ]
then
	"${ECHO}" "Couldn't initiate ssh key scan please try again (make sure the machine is online"
	"${RM}" ${WEBSERVER_PUBLIC_KEYS}
	exit
else
	"${ECHO}" "Do you want to initiate a fresh ssh key scan (might be necessary if you can't connect) or  do you want to use previously generated keys"
	"${ECHO}" "You should always use previously generated keys unless you can't connect (an previously used ip address might have been reallocated as part of scaling or redeployment"
	"${ECHO}" "Enter 'Y' to regenerate keys anything else to keep the keys you have got. You should only need to regenerate the keys very occassionally if at all"
	read response1
	if [ "${response1}" = "Y" ] || [ "${response1}" = "y" ]
	then
		"${SSH_KEYSCAN}"  -p ${SSH_PORT} ${WEB_IP} > ${WEBSERVER_PUBLIC_KEYS}
	fi
fi

if [ -f ${BUILD_HOME}/localbackups/applicationwebroot.tar.gz ] && [ -f ${BUILD_HOME}/localbackups/applicationdb.tar.gz ]
then
	"${CP}" ${BUILD_HOME}/localbackups/applicationwebroot.tar.gz ${BUILD_HOME}/localbackups/timestamp/migration-applicationsourcecode.tar.gz
	"${CP}" ${BUILD_HOME}/localbackups/applicationdb.tar.gz ${BUILD_HOME}/localbackups/timestamp/migration-database.tar.gz
else
	"${SSH}" -o ConnectTimeout=10 -o ConnectionAttempts=30 -o UserKnownHostsFile=${WEBSERVER_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${WEB_IP} "${SUDO} "${bundle_sourcecode_by_application_script}" \"/var/www/html\""
	"${SCP}" -o ConnectTimeout=10 -o ConnectionAttempts=30 -o UserKnownHostsFile=${WEBSERVER_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -P ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${WEB_IP}:/tmp/*-applicationsourcecode.tar.gz ${BUILD_HOME}/localbackups/${timestamp}/
fi

"${ECHO}" "##############################################################################################"
"${ECHO}" "The next phase is the processing of your database archive"
"${ECHO}" "Please tell me the name of the database user that this you took this database dump from, for example, database_username"
read DB_U
"${ECHO}" "##############################################################################################"
"${ECHO}" "Press <enter> to begin the processing"
read x

token_to_match="db-$("${get_variable_value_script}" REGION)-${BUILD_IDENTIFIER}"
if [ -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/VPC-ACTIVE ]
then
	ips="$("${get_server_private_ip_addresses_script}" ${token_to_match})"
else
	ips="$("${get_server_public_ip_addresses_script}" ${token_to_match})"
fi

if [ "${ips}" = "" ]
then
	"${ECHO}" "There doesn't seem to be any databases running"
	exit
fi

DIR="$(${PWD})"

"${ECHO}" "Which Database server would you like to connect to?"
count=1
for ip in ${ips}
do
	"${ECHO}" "${count}:   ${ip}"
	"${ECHO}" "Press Y/N to connect..."
	read answer
	if [ "${answer}" = "Y" ] || [ "${answer}" = "y" ]
	then
		DB_IP=${ip}
		break
	fi
	count="$((count + 1))"
done

DATABASE_PUBLIC_KEYS="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/database_${DB_IP}keys"

if [ ! -f ${DATABASE_PUBLIC_KEYS} ]
then
	"${SSH_KEYSCAN}"  -p ${SSH_PORT} ${DB_IP} > ${DATABASE_PUBLIC_KEYS}
	if [ "$(${CAT} ${DATABASE_PUBLIC_KEYS})" = "" ]
	then
		"${SSH_KEYSCAN}" ${DB_IP} > ${DATABASE_PUBLIC_KEYS}
	fi
else
	"${ECHO}" "#####################################################################################################################################################################"
	"${ECHO}" "Do you want to initiate a fresh ssh key scan (might be necessary if you can't connect) or  do you want to use previously generated keys"
	"${ECHO}" "You should always use previously generated keys unless you can't connect (an previously used ip address might have been reallocated as part of scaling or redeployment"
	"${ECHO}" "#####################################################################################################################################################################"
	"${ECHO}" "Enter 'Y' to regenerate your SSH public keys anything else to keep the keys you have got. You should only need to regenerate the keys very occassionally if at all"
	read response1
	if [ "${response1}" = "Y" ] || [ "${response1}" = "y" ]
	then
		"${SSH_KEYSCAN}"  -p ${SSH_PORT} ${DB_IP} > ${DATABASE_PUBLIC_KEYS}
	fi
fi

if [ "$(${CAT} ${DATABASE_PUBLIC_KEYS})" = "" ]
then
	"${ECHO}" "Couldn't initiate ssh key scan please try again (make sure the machine is online"
	"${RM}" ${DATABASE_PUBLIC_KEYS}
	exit
fi

"${ECHO}" "Does your server use Elliptic Curve Digital Signature Algorithm or the Rivest Shamir Adleman Algorithm for authenitcation?"

if [ -f ${BUILD_HOME}/localbackups/applicationwebroot.tar.gz ] && [ -f ${BUILD_HOME}/localbackups/applicationdb.tar.gz ]
then
	"${CP}" ${BUILD_HOME}/localbackups/applicationwebroot.tar.gz ${BUILD_HOME}/localbackups/timestamp/migration-applicationsourcecode.tar.gz
	"${CP}" ${BUILD_HOME}/localbackups/applicationdb.tar.gz ${BUILD_HOME}/localbackups/timestamp/migration-database.tar.gz
else
	"${SSH}" -o ConnectTimeout=10 -o ConnectionAttempts=30 -o UserKnownHostsFile=${DATABASE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${DB_IP} "${SUDO} "${backup_database_script}""
	"${SCP}" -o ConnectTimeout=10 -o ConnectionAttempts=30 -o UserKnownHostsFile=${DATABASE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -P ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${DB_IP}:/tmp/*-database.tar.gz ${BUILD_HOME}/localbackups/${timestamp}/
fi

"${ECHO}" "###################################################################################################"
"${ECHO}" "Thank you, your application webroot and database dump should now be available at: ${BUILD_HOME}/localbackups/${timestamp}/"
"${ECHO}" "To use these for an Agile Deployment Toolkit build, create baselined repositories from them"
"${ECHO}" "You can then deploy these applications using the Agile Deployment Toolkit and if you have migrated from another hosting solution you will be good to go"
"${ECHO}" "###################################################################################################"
