#!/bin/sh
#: Name:        ExecuteOnRemoteMachine.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (ExecuteOnRemoteMachine.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ExecuteOnRemoteMachine.sh [options]
#:              ExecuteOnRemoteMachine.sh [-h|--help]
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

if [ ! -f  ./ExecuteOnRemoteMachine.sh ]
then
	"${ECHO}" "Sorry, this script has to be run from the ${BUILD_HOME}/helpers/servers subdirectory"
	exit
fi

command="${1}"

if [ "${command}" = "" ]
then
	"${ECHO}" "Sorry, this script needs to be passed a command"
	exit
elif [ "${command}" = "shutdown" ]
then
	"${ECHO}" "This process will shutdown the machines you  select next, are you good with that, if so, press <enter>"
	read x
elif [ "${command}" = "reboot" ]
then
	"${ECHO}" "This process will reboot the machines you  select next, are you good with that, if so, press <enter>"
	read x
elif [ "${command}" = "backup" ] || [ "${command}" = "backup-db" ]
then
	if [ "${command}" = "backup" ]
	then
		"${ECHO}" "You are asking me to make a backup of your application I need to know which perodicity you want, please enter one of: hourly daily weekly monthly bimonthly"
		read period
	fi

	if [ "${command}" = "backup-db" ]
	then
		"${ECHO}" "You are asking me to make a backup of your datbase I need to know which perodicity you want, please enter one of: hourly daily weekly monthly bimonthly"
		read period
	fi

	if [ "$(${ECHO} hourly daily weekly monthly bimonthly | ${GREP} "${period}")" = "" ]
	then
		"${ECHO}" "That's not a valid period"
		exit
	fi
elif [ "${command}" = "baseline" ] || [ "${command}" = "baseline-db" ]
then
	if [ "${command}" = "baseline" ]
	then
		"${ECHO}" "You are asking me to make a baseline of your application I need you to give me a the unique identifier of the empty repository you have prepared"
		"${ECHO}" "For example, if your repository is testwebsite-webroot-sourcecode-baseline then you need to enter 'testwebsite' at the prompt below"
		"${ECHO}" "Please enter the identifier now:"
		read identifier
	fi
	if [ "${command}" = "baseline-db" ]
	then
		"${ECHO}" "You are asking me to make a baseline of your application database I need you to give me a the unique identifier of the empty repository you have prepared"
		"${ECHO}" "For example, if your repository is testwebsite-db-baseline then you need to enter 'testwebsite' at the prompt below"
		"${ECHO}" "Please enter the identifier now:"
		read identifier
	fi
fi

if [ "${command}" = "enable-wireguard-regeneration" ]
then
	"${ECHO}" "Please enter the IP address of the machine that you want to allow wireguard configuration to be regenerated for"
	read webserver_ip
fi

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

if [ "${command}" != "backup" ] && [ "${command}" != "backup-db" ]
then
	"${ECHO}" "Which class of machine do you want to execute a command on? 1:Authenticator(s), 2:Autoscaler(s), 3:ReverseProxy(s), 4:Webserver(s), 5:Database, 6: All Machines?"
	"${ECHO}" "Please enter 1, 2,3,4,5 or 6"
	read response
else
	if [ "${command}" = "backup" ]
	then
		response="4"
	elif [ "${command}" = "backup-db" ]
	then
		response="5"
	fi
fi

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

execute_on_all="0"
ip_selected="0"
response="N"
response1="N"
if [ "$(${ECHO} ${ips} | ${WC} -w)" = "1" ]
then
	MACHINE_IP="${ips}"
else
	if [ "${command}" != "backup" ] && [ "${command}" != "backup-db" ]
	then
		"${ECHO}" "Do you want to execute your command on all your ${machine_type} machines? (Y|y)"
		read response
		if [ "${response}" = "y" ] || [ "${response}" = "Y" ]
		then
			execute_on_all="1"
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
	else
		if [ "${command}" = "backup" ]
		then
			no_webservers="$(${ECHO} ${ips} | ${WC} -w)"
			"${ECHO}" "There is ${no_webservers} running please enter which webserver number you want to make a back up of, in the range 1-${no_webservers}"
			read webserver_no
			if ( ! [ "${webserver_no}" -eq "${webserver_no}" ] ) 2>/dev/null
			then
				"${ECHO}" "Sorry integers only"
				exit
			elif [ "${webserver_no}" -lt "1" ] || [ "${webserver_no}" -gt "${no_webservers}" ]
			then
				"${ECHO}" "That's outside the range of machine indexes"
				exit
			fi
		elif [ "${command}" = "backup-db" ]
		then
			webserver_no="1"
		fi
		MACHINE_IP="$(${ECHO} ${ips} | ${CUT} -d " " -f ${webserver_no})"
	fi
fi

if [ "${execute_on_all}" = "0" ]
then
	MACHINE_IPS="${MACHINE_IP}"
fi

for MACHINE_IP in ${MACHINE_IPS}
do
	SERVER_USERNAME="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER)"
	SERVER_USER_PASSWORD="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSERPASSWORD)"
	SUDO="DEBIAN_FRONTEND=noninteractive ${ECHO} ${SERVER_USER_PASSWORD} | ${SUDO} -S "
	SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"
	ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"
	MACHINE_PUBLIC_KEYS="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/${machine_type}_${MACHINE_IP}keys"

	take_webserver_offline_script="/home/${SERVER_USERNAME}/webserver/TakeWebserverOffline.sh"
	shutdown_this_machine_script="/home/${SERVER_USERNAME}/utilities/housekeeping/ShutdownThisMachine.sh"
	backup_script="/home/${SERVER_USERNAME}/application/backup/Backup.sh"
	create_baseline_script="/home/${SERVER_USERNAME}/application/baseline/CreateBaseline.sh"
	create_db_baseline_script="/home/${SERVER_USERNAME}/application/baseline/CreateDBBaseline.sh"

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
	"${ECHO}" "Executing command on machine with IP address ${MACHINE_IP}"
	"${ECHO}"

	if [ "${command}" = "shutdown" ]
	then
		"${SSH}" -o ConnectTimeout=5 -o ConnectionAttempts=2 -o UserKnownHostsFile=${MACHINE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${MACHINE_IP} "${SUDO} "${take_webserver_offline_script}""
		"${SSH}" -o ConnectTimeout=5 -o ConnectionAttempts=2 -o UserKnownHostsFile=${MACHINE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${MACHINE_IP} "${SUDO} "${shutdown_this_machine_script}" halt"
	elif [ "${command}" = "reboot" ]
	then
		"${SSH}" -o ConnectTimeout=5 -o ConnectionAttempts=2 -o UserKnownHostsFile=${MACHINE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${MACHINE_IP} "${SUDO} ${SHUTDOWN} -r now"
	elif [ "${command}" = "backup" ]
	then
		"${SSH}" -o ConnectTimeout=5 -o ConnectionAttempts=2 -o UserKnownHostsFile=${MACHINE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${MACHINE_IP} "${SUDO} "${backup_script}" ${period} ${BUILD_IDENTIFIER}"
	elif [ "${command}" = "backup-db" ]
	then
		"${SSH}" -o ConnectTimeout=5 -o ConnectionAttempts=2 -o UserKnownHostsFile=${MACHINE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${MACHINE_IP} "${SUDO} "${backup_script}" ${period} ${BUILD_IDENTIFIER}"
	elif [ "${command}" = "baseline" ]
	then
		"${SSH}" -o ConnectTimeout=5 -o ConnectionAttempts=2 -o UserKnownHostsFile=${MACHINE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${MACHINE_IP} "${SUDO} "${create_baseline_script}" ${identifier}"
	elif [ "${command}" = "baseline-db" ]
	then
		"${SSH}" -o ConnectTimeout=5 -o ConnectionAttempts=2 -o UserKnownHostsFile=${MACHINE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${MACHINE_IP} "${SUDO} "${create_db_baseline_script}" ${identifier}"
	elif [ "${command}" = "prevent-webserver-temination" ]
	then
		#this stops the autoscaler from terminating webservers if they are unresponsive because of maintenance or something you are doing and you don't want them terminated
		"${SSH}" -o ConnectTimeout=5 -o ConnectionAttempts=2 -o UserKnownHostsFile=${MACHINE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${MACHINE_IP} "${SUDO} ${TOUCH} /home/${SERVER_USERNAME}/runtime/PREVENT_WEBSERVER_TERMINATIONS"
	elif [ "${command}" = "reenable-webserver-temination" ]
	then
		"${SSH}" -o ConnectTimeout=5 -o ConnectionAttempts=2 -o UserKnownHostsFile=${MACHINE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${MACHINE_IP} "${SUDO} ${RM} /home/${SERVER_USERNAME}/runtime/PREVENT_WEBSERVER_TERMINATIONS"
	elif [ "${command}" = "enable-wireguard-regeneration" ]
	then
		"${SSH}" -o ConnectTimeout=5 -o ConnectionAttempts=2 -o UserKnownHostsFile=${MACHINE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${MACHINE_IP} "${SUDO} ${TOUCH} /home/${SERVER_USERNAME}/runtime/wire-guard/RESET_EMAIL_NOTIFICATION"
	else
		"${SSH}" -o ConnectTimeout=5 -o ConnectionAttempts=2 -o UserKnownHostsFile=${MACHINE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USERNAME}@${MACHINE_IP} "${command}"
	fi
done
