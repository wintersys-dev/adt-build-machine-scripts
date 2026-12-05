#!/bin/sh
#: Name:        CopyToRemoteMachine.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (CopyToRemoteMachine.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       CopyToRemoteMachine.sh [options]
#:              CopyToRemoteMachine.sh [-h|--help]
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

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
get_server_private_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPrivateIPAddresses.sh"
get_server_public_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPublicIPAddresses.sh"

if [ ! -f  ./CopyToRemoteMachine.sh ]
then
	"${ECHO}" "Sorry, this script has to be run from the ${BUILD_HOME}/helpers/servers subdirectory"
	exit
fi

sourcefile="${1}"

if [ "${sourcefile}" = "" ]
then
	"${ECHO}" "Please tell me the full path to the location of the file you wish to copy to the remote machine for example, ${BUILD_HOME}/migrationdirectory/archive.tar.gz"
	read sourcefile
	while [ "$(${LS} ${sourcefile})" = "" ]
	do
		"${ECHO}" "Sorry, can't find that file please tell me again"
		"${ECHO}" "Please tell me the full path to the location of the file you wish to copy to the remote machine for example, ${BUILD_HOME}/migrationdirectory/archive.tar.gz"
		read sourcefile
	done
fi

"${ECHO}" "Please enter the full path to the directory you would like to copy the file to on the remove machine. The user ${SERVER_USER} must have write permission"
read remotedir

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

"${ECHO}" "Which class of machine do you want to execute a command on? 1:Authenticator(s), 2:Autoscaler(s), 3:ReverseProxy(s), 4:Webserver(s), 5:Database 6:All Machines?"
"${ECHO}" "Please enter 1, 2,3,4,5 or 6"
read response

if [ "$(${ECHO} 1 2 3 4 5 6 | ${GREP} ${response})" = "" ]
then
	"${ECHO}" "That's not a valid option"
	exit
fi

if [ "${response}" = "1" ]
then
	machine_type="authenticator"
	machine_type_token="auth"
elif [ "${response}" = "2" ]
then
	machine_type="autoscaler"
	machine_type_token="as"
elif [ "${response}" = "3" ]
then
	machine_type="reverseproxy"
	machine_type_token="rp"
elif [ "${response}" = "4" ]
then
	machine_type="webserver"
	machine_type_token="ws"
elif [ "${response}" = "5" ]
then
	machine_type="database"
	machine_type_token="db"
elif [ "${response}" = "6" ]
then
	machine_type="machine"
	machine_type_token=""
fi

"${ECHO}" "Which Cloudhost are you using? 1) Digital Ocean 2) Exoscale 3) Linode 4) Vultr. Please Enter the number for your cloudhost"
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

"${ECHO}" "What is the build identifier you want to connect to?"
"${ECHO}" "You have these builds to choose from: "

"${LS}" ${BUILD_HOME}/runtime/${CLOUDHOST}

"${ECHO}" "Please enter the name of the build of the server you wish to connect with"
read BUILD_IDENTIFIER
"${ECHO}" "${BUILD_IDENTIFIER}" > ${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER

if [ "${CLOUDHOST}" = "vultr" ]
then
	export VULTR_API_KEY="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/TOKEN)"
fi

token_to_match="${machine_type_token}-$("${get_variable_value_script}" REGION)-${BUILD_IDENTIFIER}"

if [ -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/VPC-ACTIVE ]
then
	ips="$("${get_server_private_ip_addresses_script}" ${token_to_match})"
else
	ips="$("${get_server_public_ip_addresses_script}" ${token_to_match})"
fi

if [ "$(${ECHO} ${ips} | ${GREP} 'Error')" != "" ]
then
	"${ECHO}" "There doesn't seem to be any ${machine_type}s running"
	exit
fi

copy_to_all="0"
ip_selected="0"
response="N"
response1="N"
if [ "$(${ECHO} ${ips} | ${WC} -w)" = "1" ]
then
	MACHINE_IP="${ips}"
else
	"${ECHO}" "Do you want to execute your command on all your  ${machine_type} machines? (Y|y)"
	read response
	if [ "${response}" = "y" ] || [ "${response}" = "Y" ]
	then
		copy_to_all="1"
		MACHINE_IPS="${ips}"
	else
		"${ECHO}" "OK, which ${machine_type} would you like to connect to?"
		count="1"
		for ip in ${ips}
		do
			if [ "${ip_selected}" = "0" ]
			then
				"${ECHO}" "${count}:   ${ip}"
				"${ECHO}" "Press Y/N to connect..."
				read response1

				if [ "${response1}" = "Y" ] || [ "${response1}" = "y" ]
				then
					MACHINE_IP=${ip}
					ip_selected="1"
				fi
				count="$((count + 1))"
			fi
		done
		if [ "${response1}" = "N" ]
		then
			exit
		fi
	fi
fi

if [ "${copy_to_all}" = "0" ]
then
	MACHINE_IPS="${MACHINE_IP}"
fi

for MACHINE_IP in ${MACHINE_IPS}
do
	SERVER_USER="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER)"
	SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"
	ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"
	MACHINE_PUBLIC_KEYS="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/${machine_type}_${MACHINE_IP}keys"

	if [ ! -f ${MACHINE_PUBLIC_KEYS} ]
	then
		"${SSH_KEYSCAN}"  -p ${SSH_PORT} ${MACHINE_IP} > ${MACHINE_PUBLIC_KEYS}
	fi

	if [ "$(${CAT} ${MACHINE_PUBLIC_KEYS})" = "" ]
	then
		"${ECHO}" "Couldn't initiate ssh key scan please try again (make sure the machine is online"
		"${RM}" ${MACHINE_PUBLIC_KEYS}
		exit
	fi

	"${ECHO}"
	"${ECHO}" "Copying file ${sourcefile} to machine with IP address:  ${MACHINE_IP}"
	"${ECHO}"

	"${SCP}" -o ConnectTimeout=5 -o ConnectionAttempts=2 -o UserKnownHostsFile=${MACHINE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -P ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${sourcefile} ${SERVER_USER}@${MACHINE_IP}:${remotedir}

done
