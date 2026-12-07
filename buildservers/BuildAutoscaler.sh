#!/bin/sh
#: Name:        BuildAutoscaler.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (BuildAutoscaler.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       BuildAutoscaler.sh [options]
#:              BuildAutoscaler.sh [-h|--help]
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
provision_server_script="${BUILD_HOME}/services/server/ProvisionServer.sh"
is_instance_running_script="${BUILD_HOME}/services/server/IsInstanceRunning.sh"
get_server_public_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPublicIPAddresses.sh"
get_server_private_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPrivateIPAddresses.sh"
list_from_datastore_script="${BUILD_HOME}/services/datastore/operations/ListFromDatastore.sh"
delete_from_datastore_script="${BUILD_HOME}/services/datastore/operations/DeleteFromDatastore.sh"
put_to_datastore_script="${BUILD_HOME}/services/datastore/operations/PutToDatastore.sh"
terminate_server_script="${BUILD_HOME}/services/server/TerminateServer.sh"
number_of_servers_script="${BUILD_HOME}/services/server/NumberOfServers.sh"

finished="0" #If the build succeeds, this will be set to "1"
counter="0" #This keeps track of how many build attempts there have been

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

status () {
	"${log_status_messages_script}" "${1}" "orange"
}

status ""
status ""
status ""
status "#########################AUTOSCALER BUILD MESSAGES ARE IN ORANGE#######################"

BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
REGION="$("${get_variable_value_script}" REGION)"
WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"
WEBSITE_DISPLAY_NAME="$("${get_variable_value_script}" WEBSITE_DISPLAY_NAME)"
NO_AUTOSCALERS="$("${get_variable_value_script}" NO_AUTOSCALERS)"
BUILDOS="$("${get_variable_value_script}" BUILDOS)"
BUILDOS_VERSION="$("${get_variable_value_script}" BUILDOS_VERSION)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"
INFRASTRUCTURE_REPOSITORY_OWNER="$("${get_variable_value_script}" INFRASTRUCTURE_REPOSITORY_OWNER)"
NO_AUTOSCALERS="$("${get_variable_value_script}" NO_AUTOSCALERS)"
AS_SERVER_TYPE="$("${get_variable_value_script}" AS_SERVER_TYPE)"
SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"
ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"

SERVER_USER="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER)"
SERVER_USER_PASSWORD="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSERPASSWORD)"
OPTIONS="-o ConnectTimeout=10 -o ConnectionAttempts=5 -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no "

BUILD_KEY="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER}"
SUDO="DEBIAN_FRONTEND=noninteractive ${ECHO} ${SERVER_USER_PASSWORD} | ${SUDO} -S "

# If finished=1, then we know that the autoscaler has been successfully built. We try up to 5 times before we give up if it fails
while [ "${finished}" != "1" ] && [ "${counter}" -lt "5" ]
do
	counter="$((counter + 1))"
	#If we are building multiple autoscalers we see how many autoscalers are running and number our current autoscaler relative to that
	autoscaler_no="${1}"

	status "OK... Building autoscaler ${autoscaler_no}. This is the ${counter} attempt of 5"

	WEBSITE_IDENTIFIER="$(${ECHO} ${WEBSITE_URL} | ${SED} 's/\./-/g')"
	WEBSITE_DISPLAY_NAME_FILE="$(${ECHO} ${WEBSITE_DISPLAY_NAME} | ${SED} 's/ /_/g')"

	#As long as this autoscaler number is lower or equal to the number of autoscalers we want, proceed with the build
	if [ "${autoscaler_no}" -le "${NO_AUTOSCALERS}" ]
	then
		ip=""
		#Set a unique identifier and name for our new autoscaler server including which number autoscaler it is
		RND="$(${ECHO} ${SERVER_USER} | ${FOLD} -w 4 | ${HEAD} -n 1)"
		autoscaler_name="NO-${autoscaler_no}-as-${REGION}-${BUILD_IDENTIFIER}-${RND}"

		status "Initialising a new server machine, please wait......"

		server_started="0"
		while [ "${server_started}" = "0" ]
		do
			count="0"
			#Actually create the autoscaler machine. If the create fails, keep trying
			"${provision_server_script}" "${AS_SERVER_TYPE}" "${autoscaler_name}" "adt-autoscaler"

			if [ "$?" != "0" ]
			then
				status "Could not create autoscaler machine"
				"${TOUCH}" /tmp/END_IT_ALL
			fi

			status "Interrogating for autoscaler instance being available....if this goes on forever there is a problem"
			count="0"
			while [ "$("${is_instance_running_script}" "${autoscaler_name}")" != "running" ] && [ "${count}" -lt "120" ]
			do
				"${SLEEP}" 1
				count="$((count + 1))"
			done

			if [ "${count}" = "120" ]
			then
				status "Machine ${autoscaler_name} didn't provision correctly"
				"${TOUCH}" /tmp/END_IT_ALL
			fi

			status "Autoscaler type VPS instance is now available"

			#Get the ip addresses of the server we have just built
			ip=""
			private_ip=""
			count="0"

			status "Interrogating for autoscaler ip addresses....."

			while ( [ "${ip}" = "" ] || [ "${private_ip}" = "" ] ) && [ "${count}" -lt "10" ]
			do
				ip="$("${get_server_public_ip_addresses_script}" "${autoscaler_name}" | ${GREP} -P "^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$")"
				private_ip="$("${get_server_private_ip_addresses_script}" "${autoscaler_name}"  | ${GREP} -P "^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$")"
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
				status "I haven't been able to start your server for you, trying again...."
			fi
		done

		status "It looks like the machine has booted OK"

		#We should record the ip addresses of our new autoscaler in the S3 datastore for future reference
		if [ "${autoscaler_no}" = "1" ]
		then
			if [ "$("${list_from_datastore_script}" "config" "autoscalerpublicips/*")" != "" ]
			then
				"${delete_from_datastore_script}" "config" "autoscalerpublicips" "local"
			fi
			if [ "$("${list_from_datastore_script}" "config" "autoscalerips/*")" != "" ]
			then
				"${delete_from_datastore_script}" "config" "autoscalerips" "local"
			fi
		fi
		"${put_to_datastore_script}" "config" "${ip}" "autoscalerpublicips/" "local" "no"
		"${put_to_datastore_script}" "config" "${private_ip}" "autoscalerips/" "local" "no"

		#If the build machine is attached to the VPC that the servers are in then we need the private IP address to connect to this autoscaler
		#with, otherwise we have to use the public IP address
		if [ "${BUILD_MACHINE_VPC}" = "1" ]
		then
			as_active_ip="${private_ip}"
		elif [ "${BUILD_MACHINE_VPC}" = "0" ]
		then
			as_active_ip="${ip}"
		fi

		status "Have got the ip addresses for your autoscaler (${autoscaler_name})"
		status "Public IP address: ${ip}"
		status "Private IP address: ${private_ip}"

		if [ ! -d ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys ]
		then
			"${MKDIR}" -p ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys
		fi

		status "Waiting for the autoscaling machine ${autoscaler_name} to complete its build. If you are waiting on this for more than 10 minutes, something is likely wrong"
		status "This is the current time for your reference $(${DATE})"

		finished="0"
		alive=""
		count="0"

		while [ "${alive}" != "AUTOSCALER_READY" ] && [ "${count}" -lt "300" ]
		do
			count="$((count + 1))"
			"${SLEEP}" 2
			if ${SSH} -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS} "${SERVER_USER}@${as_active_ip}" "/usr/bin/test -f /home/${SERVER_USER}/runtime/AUTOSCALER_READY"
			then
				alive="AUTOSCALER_READY"
			fi
		done

		if [ "${count}" = "300" ]
		then
			finished="0"
		else
			finished="1"
		fi

		#If $done != 1 then it means the DB server didn't build correctly and fully, so destroy the machine it was being built on
		if [ "${finished}" != "1" ]
		then
			#If we are here then we believe that the autoscaler didn't build correctly
			status "#########################################################################################################################"
			status "Hi, an autoscaler didn't seem to build correctly. I can destroy it and I can try again to build a new autoscaler for you."
			status "#########################################################################################################################"
			status "Press the <enter> key to be continue with the next attempt <ctrl - c> to exit"

			if [ "${HARDCORE}" != "1" ]
			then
				read response
			fi

			#Delete the autoscaler IP addresses from the S3 datastore because they were clearly not needed because of failure
			"${delete_from_datastore_script}" "config" "autoscalerpublicips" "local"
			"${delete_from_datastore_script}" "config" "autoscalerips" "local"
			"${terminate_server_script}" ${ip}

			status "Probing for the termination of the failed autoscaler machine so that a new one can be built"
			status "If this goes on forever, please investigate"
			#Wait until we are sure that the autoscaler server(s) are destroyed because of a faulty build
			while [ "$("${number_of_servers_script}" "NO-${autoscaler_no}-${REGION}-${BUILD_IDENTIFIER}" 2>/dev/null)" != "0" ]
			do
				"${SLEEP}" 5
			done
		else
			#Happy days, if we are here then the autoscaler has built correctly
			status "An autoscaler (${autoscaler_name}) has built correctly ($(${DATE})) and is accepting connections"
		fi
	else
		#An appropriate looking autoscaler is already running in the current region
		status "Configured to use ${NO_AUTOSCALERS} autoscalers and found ${autoscaler_no} running whilst trying to build more"
		status "The autoscaler you are asking me to build looks like it's excess to the configured requirements"
		status "Will not be creating autoscaler"
		"${TOUCH}" /tmp/END_IT_ALL
		finished="1"
	fi
done

#If our count got to 5, then we know that none of the attempts succeeded in building our autoscaler, so, report this and exit because we can't run without an autoscaler
if [ "${counter}" = "5" ]
then
	status "The infrastructure failed to intialise because of a build problem with the autoscaler, please investigate, correct and rebuild"
	"${TOUCH}" /tmp/END_IT_ALL
fi
