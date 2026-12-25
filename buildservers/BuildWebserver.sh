#!/bin/sh
#: Name:        BuildWebserver.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (BuildWebserver.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       BuildWebserver.sh [options]
#:              BuildWebserver.sh [-h|--help]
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
set -x
set -e

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
provision_server_script="${BUILD_HOME}/services/server/ProvisionServer.sh"
is_instance_running_script="${BUILD_HOME}/services/server/IsInstanceRunning.sh"
get_server_public_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPublicIPAddresses.sh"
get_server_private_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPrivateIPAddresses.sh"
list_from_datastore_script="${BUILD_HOME}/services/datastore/operations/ListFromDatastore.sh"
delete_from_datastore_script="${BUILD_HOME}/services/datastore/operations/DeleteFromDatastore.sh"
put_to_datastore_script="${BUILD_HOME}/services/datastore/operations/PutToDatastore.sh"
initialise_dns_record_script="${BUILD_HOME}/initialisation/InitialiseDNSRecord.sh"
is_hardcore_build_script="${BUILD_HOME}/helpers/services/IsHardcoreBuild.sh"
terminate_server_script="${BUILD_HOME}/services/server/TerminateServer.sh"
number_of_servers_script="${BUILD_HOME}/services/server/NumberOfServers.sh"

finished="0" #This will tell us if the build has failed or succeeded finished="1" means the build succeeded
counter="0" #This tracks how many build attempts there has been

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

status () {
	"${log_status_messages_script}" "${1}" "purple"
}

status ""
status ""
status ""
status "#########################WEBSERVER BUILD MESSAGES ARE IN PURPLE#######################"

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"
REGION="$("${get_variable_value_script}" REGION)"
BUILDOS="$("${get_variable_value_script}" BUILDOS)"
BUILDOS_VERSION="$("${get_variable_value_script}" BUILDOS_VERSION)"
WS_SERVER_TYPE="$("${get_variable_value_script}" WS_SERVER_TYPE)"
NO_AUTOSCALER="$("${get_variable_value_script}" NO_AUTOSCALER)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
BUILD_FROM_SNAPSHOT="$("${get_variable_value_script}" BUILD_FROM_SNAPSHOT)"
INFRASTRUCTURE_REPOSITORY_OWNER="$("${get_variable_value_script}" INFRASTRUCTURE_REPOSITORY_OWNER)"
NO_REVERSE_PROXIES="$("${get_variable_value_script}" NO_REVERSE_PROXIES)"
AUTHENTICATOR_TYPE="$("${get_variable_value_script}" AUTHENTICATOR_TYPE)"
WEBSERVER_CHOICE="$("${get_variable_value_script}" WEBSERVER_CHOICE)"
MOD_SECURITY="$("${get_variable_value_script}" MOD_SECURITY)"
SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
MULTI_REGION="$("${get_variable_value_script}" MULTI_REGION)"
NO_WEBSERVERS="$("${get_variable_value_script}" NO_WEBSERVERS)"
ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"

SERVER_USER="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER)"
SERVER_USER_PASSWORD="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSERPASSWORD)"

OPTIONS="-o ConnectTimeout=10 -o ConnectionAttempts=5 -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no "
OPTIONS_AUTOSCALER="-o ConnectTimeout=10 -o ConnectionAttempts=5 -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no "
BUILD_KEY="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER}"
SUDO="DEBIAN_FRONTEND=noninteractive ${ECHO} ${SERVER_USER_PASSWORD} | ${SUDO} -S "

#If "finished" is set to 1, then we know that a webserver has been successfully built and is running.
#Try up to 5 times if the webserver is failing to complete its build
while [ "${finished}" != "1" ] && [ "${counter}" -lt "5" ]
do
	counter="$((counter + 1))"
	webserver_no="${1}"

	status "OK... Building webserver ${webserver_no}. This is the ${counter} attempt of 5"
	WEBSITE_IDENTIFIER="$(${ECHO} ${WEBSITE_URL} | ${SED} 's/\./-/g')"

	if [ "${NO_AYOSCALERS}" = "" ]
	then
		NO_AUTOSCALERS="0"
	fi

	no_autoscalers="${NO_AUTOSCALERS}"
	webserver_index="${webserver_no}"

	if [ "${no_autoscalers}" = "0" ]
	then
		autoscaler_no="0"
	else
		if [ "${webserver_index}" -gt "${no_autoscalers}" ]
		then
			autoscaler_no="$((webserver_index - no_autoscalers))"
			while [ "${autoscaler_no}" -gt "${no_autoscalers}" ]
			do
				autoscaler_no="$((webserver_index - no_autoscalers))"
				webserver_index="${autoscaler_no}"
			done
		else
			autoscaler_no="${webserver_index}"
		fi
	fi

	#Check if there is a webserver already running. If there is, then skip building the webserver
	if [ "${webserver_no}" -le "${NO_WEBSERVERS}" ]
	then
		ip=""
		#Construct a unique name for this webserver
		RND="$(${ECHO} ${SERVER_USER} | ${FOLD} -w 4 | ${HEAD} -n 1)"
		webserver_name="ws-${REGION}-${BUILD_IDENTIFIER}-${autoscaler_no}-${RND}-init-${webserver_no}"

		status "Initialising a new server machine, please wait......"

		server_started="0"
		while [ "${server_started}" = "0" ]
		do
			count="0"
			#Actually start the server machine. Following this, there will be an active machine instance running on your cloud provider
			"${provision_server_script}" "${WS_SERVER_TYPE}" "${webserver_name}" "adt-webserver"

			if [ "$?" != "0" ]
			then
				status "Could not create webmaster machine"
				"${TOUCH}" /tmp/END_IT_ALL
			fi

			status "Interrogating for webserver instance being available....if this goes on forever there is a problem"
			count="0"
			while [ "$("${is_instance_running_script}" "${webserver_name}")" != "running" ] && [ "${count}" -lt "120" ]
			do
				"${SLEEP}" 1
				count="$((count + 1))"
			done

			if [ "${count}" = "120" ]
			then
				status "Machine ${webserver_name} didn't provision correctly"
				"${TOUCH}" /tmp/END_IT_ALL
			fi

			status "Webserver type VPS instance is now available"

			#Check that the server has been assigned its IP addresses and that they are active
			ip=""
			private_ip=""
			count="0"

			status "Interrogating for webserver ip address....."

			#Keep trying until we get the ip addresses of our new machine, both public and private ips
			while ( [ "${ip}" = "" ] || [ "${private_ip}" = "" ] ) || [ "${ip}" = "0.0.0.0" ] && [ "${count}" -lt "10" ]
			do
				ip="$("${get_server_public_ip_addresses_script}" "${webserver_name}"  | ${GREP} -P "^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$")"
				private_ip="$("${get_server_private_ip_addresses_script}" "${webserver_name}"  | ${GREP} -P "^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$")"
				"${SLEEP}" 5
				count="$((count + 1))"
			done

			if [ "${ip}" != "" ] && [ "${private_ip}" != "" ]
			then
				server_started="1"
			elif [ "${ip}" != "" ] && [ "${private_ip}" = "" ]
			then
				status "Found a public ip address but not a private ip address"
				status "This likely means that there is some sort problem with the VPC"
			else
				status "I haven't been able to start your server, trying again...."
			fi
		done

		WSIP_PUBLIC=${ip}
		WSIP_PRIVATE=${private_ip}

		#	if ( [ "${MULTI_REGION}" = "1" ] )
		#		then
		#			${BUILD_HOME}/services/datastore/configwrapper/PutToConfigDatastore.sh ${WSIP_PUBLIC} multiregionwebserverpublicips/${public_ip} "no"
		#		fi

		#Store our IP addresses in the S3 datastore
		if [ "${webserver_no}" = "1" ]
		then
			if [ "$("${list_from_datastore_script}" "config" "webserverpublicips/*")" != "" ]
			then
				"${delete_from_datastore_script}" "config" "webserverpublicips" "local"
			fi
			if [ "$("${list_from_datastore_script}" "config" "webserverips/*")" != "" ]
			then
				"${delete_from_datastore_script}" "config" "webserverips" "local"
			fi
		fi
		"${put_to_datastore_script}" "config" "${ip}" "webserverpublicips/" "local" "no"
		"${put_to_datastore_script}" "config" "${private_ip}" "webserverips/" "local" "no"

		#If the build machine is attached to the VPC we want the private IP address if not we want the public one

		if [ "${BUILD_MACHINE_VPC}" = "1" ]
		then
			ws_active_ip="${WSIP_PRIVATE}"
		elif [ "${BUILD_MACHINE_VPC}" = "0" ]
		then
			ws_active_ip="${WSIP_PUBLIC}"
		fi

		status "Have got the ip addresses for your webserver (${webserver_name})"
		status "Public IP address: ${WSIP_PUBLIC}"
		status "Private IP address: ${WSIP_PRIVATE}"

		if [ ! -d ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys ]
		then
			"${MKDIR}" -p ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys
		fi

		status "Waiting for the webserver machine ${webserver_name} to complete its build. If you are waiting on this for more than 10 minutes, something is likely wrong"
		status "This is the current time for your reference $(${DATE})"

		#So, looking good. Now what we have to do is keep monitoring for the build process for our webserver to complete
		finished="0"
		alive=""
		count="0"

		probe_attempts="600"

		if [ "$(${GREP} "^${WEBSERVER_CHOICE}:source" ${BUILD_HOME}/configuration/software.dat)" != "" ] && [ "${BUILD_FROM_SNAPSHOT}" != "1" ]
		then
			status "${webserver_name} is compiling from source, it may take a bit longer"
			probe_attempts="$((probe_attempts + 150))"
			if [ "${MOD_SECURITY}" = "1" ]
			then
				probe_attempts="$((probe_attempts + 300))"
			fi
		fi

		while [ "${alive}" != "WEBSERVER_READY" ] && [ "${count}" -lt "${probe_attempts}" ]
		do
			count="$((count + 1))"
			"${SLEEP}" 60
			if ${SSH} -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS} "${SERVER_USER}@${ws_active_ip}" "/usr/bin/test -f /home/${SERVER_USER}/runtime/WEBSERVER_READY"
			then
				alive="WEBSERVER_READY"
			fi
			#	alive="$(${SSH} -q -p ${SSH_PORT} -i ${BUILD_KEY} ${OPTIONS} ${SERVER_USER}@${ws_active_ip} "/usr/bin/test -f /home/${SERVER_USER}/runtime/WEBSERVER_READY && "${ECHO}" 'WEBSERVER_READY'")"
		done

		if [ "${count}" = "${probe_attempts}" ]
		then
			#If we are here then the build didn't succeed
			finished="0"
		else
			#If we are here then the build did succeed and we can add the IP address to the DNS system
			if [ "${NO_REVERSE_PROXIES}" = "0" ]
			then
				if [ ! -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/WS_DNS_PRIMED ]
				then
					"${TOUCH}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/WS_DNS_PRIMED
					"${initialise_dns_record_script}" ${ip} "primary" ${WEBSITE_URL} "no"
				else
					"${initialise_dns_record_script}" ${ip} "secondary" ${WEBSITE_URL} "no"
				fi
			fi
			finished="1"
		fi

		#If $done != 1, then the webserver didn't build properly, so, destroy the machine
		if [ "${finished}" != "1" ]
		then
			status "################################################################################################################"
			status "Hi, a webserver didn't seem to build correctly. I can destroy it and I can try to build a new webserver for you"
			status "################################################################################################################"
			status "Press the <enter> key to be continue with the next attempt <ctrl - c> to exit"

			if [ "$("${is_hardcore_build_script}")" != "1" ]
			then
				read response
			fi

			#We don't want the IP addresses of a failed build in our S3 datastore
			"${delete_from_datastore_script}" "config" "webserverpublicips" "local"
			"${delete_from_datastore_script}" "config" "webserverips" "local"

			"${terminate_server_script}" ${WSIP_PUBLIC}

			status "Probing for the termination of the failed webserver machine so that a new one can be built"
			status "If this goes on forever, please investigate"
			#Wait until we are sure that the webserver is destroyed because of a faulty build
			while [ "$("$number_of_servers_script" "ws-${REGION}-${BUILD_IDENTIFIER}" 2>/dev/null)" != "0" ]
			do
				"${SLEEP}" 30
			done
		else
			#Happy days if we are here. we believe a build has been successful
			status "A webserver (${webserver_name}) has built correctly ($("${DATE}")) and is accepting connections"
		fi
	else
		#Am appropriate webserver seems to be already running for this reason
		status "Configured to use ${NO_WEBSERVERS} webservers and found ${webserver_no} running whilst trying to build more"
		status "The webserver you are asking me to build looks like it's excess to the configured requirements"
		status "Will not be creating webserver"
		"${TOUCH}" /tmp/END_IT_ALL
		finished="1"
	fi
done

#If we get to here then we know that the webserver didn't build properly after several attempts, so report it and exit
if [ "${counter}" = "5" ]
then
	status "The infrastructure failed to intialise because of a build problem, plese investigate, correct and rebuild"
	"${TOUCH}" /tmp/END_IT_ALL
fi
