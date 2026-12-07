#!/bin/sh
#: Name:        BuildAuthenticator.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (BuildAuthenticator.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       BuildAuthenticator.sh [options]
#:              BuildAuthenticator.sh [-h|--help]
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
initialise_dns_record_script="${BUILD_HOME}/initialisation/InitialiseDNSRecord.sh"
is_hardcore_build_script="${BUILD_HOME}/helpers/services/IsHardcoreBuild.sh"
terminate_server_script="${BUILD_HOME}/services/server/TerminateServer.sh"
number_of_servers_script="${BUILD_HOME}/services/server/NumberOfServers.sh"

finished=0 #This will be set to 1 if the build is valid
counter="0" #This counts how many attempted builds there have been

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

status () {
	"${log_status_messages_script}" "${1}" "blue"
}

status ""
status ""
status ""
status "#########################AUTHENTICATION SERVER BUILD MESSAGES ARE IN BLUE#######################"

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
REGION="$("${get_variable_value_script}" REGION)"
MULTI_REGION="$("${get_variable_value_script}" MULTI_REGION)"
PRIMARY_REGION="$("${get_variable_value_script}" PRIMARY_REGION)"
BUILDOS="$("${get_variable_value_script}" BUILDOS)"
BUILDOS_VERSION="$("${get_variable_value_script}" BUILDOS_VERSION)"
AUTH_SERVER_TYPE="$("${get_variable_value_script}" AUTH_SERVER_TYPE)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
BUILD_FROM_SNAPSHOT="$("${get_variable_value_script}" BUILD_FROM_SNAPSHOT)"
WEBSERVER_CHOICE="$("${get_variable_value_script}" WEBSERVER_CHOICE)"
MOD_SECURITY="$("${get_variable_value_script}" MOD_SECURITY)"
SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
WEBSITE_URL="$("${get_variable_value_script}" AUTH_SERVER_URL)"
NO_AUTHENTICATORS="$("${get_variable_value_script}" NO_AUTHENTICATORS)"
ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"
SERVER_USER="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER)"
SERVER_USER_PASSWORD="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSERPASSWORD)"

OPTIONS="-o ConnectTimeout=10 -o ConnectionAttempts=5 -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no "
BUILD_KEY="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER}"
SUDO="DEBIAN_FRONTEND=noninteractive ${ECHO} ${SERVER_USER_PASSWORD} | ${SUDO} -S "

#If "finished" is set to 1, then we know that a authentication server has been successfully built and is running.
#Try up to 5 times if the authenticator is failing to complete its build
while [ "${finished}" != "1" ] && [ "${counter}" -lt "5" ]
do
	counter="$((counter + 1))"
	authenticator_no="${1}"

	status "OK... Building an authentication server. This is the ${counter} attempt of 5"

	#Check if there is an reverse proxy already running. If there is, then skip building the reverse proxy
	if [ "${authenticator_no}" -le "${NO_AUTHENTICATORS}" ]
	then
		ip=""
		#Construct a unique name for this authentication server
		RND="$(${ECHO} ${SERVER_USER} | ${FOLD} -w 4 | ${HEAD} -n 1)"
		authenticator_name="NO-${authenticator_no}-auth-${REGION}-${BUILD_IDENTIFIER}-${RND}"

		status "Initialising a new server machine, please wait......"

		server_started="0"
		while [ "${server_started}" = "0" ]
		do
			count="0"
			#Actually start the server machine. Following this, there will be an active machine instance running on your cloud provider
			"${provision_server_script}" "${AUTH_SERVER_TYPE}" "${authenticator_name}" "adt-authenticator"

			if [ "$?" != "0" ]
			then
				status "Could not create authenticator machine"
				"${TOUCH}" /tmp/END_IT_ALL
			fi

			status "Interrogating for authenticator instance being available....if this goes on forever there is a problem"
			count="0"
			while [ "$("${is_instance_running_script}" "${authenticator_name}")" != "running" ] && [ "${count}" -lt "120" ]
			do
				"${SLEEP}" 1
				count="$((count + 1))"
			done

			if [ "${count}" = "120" ]
			then
				status "Machine ${authenticator_name} didn't provision correctly"
				"${TOUCH}" /tmp/END_IT_ALL
			fi

			status "Authenticator type VPS instance is now available"

			#Check that the server has been assigned its IP addresses and that they are active
			ip=""
			private_ip=""
			count="0"

			status "Interrogating for authenticator ip address....."

			#Keep trying until we get the ip addresses of our new machine, both public and private ips
			while ( [ "${ip}" = "" ] || [ "${private_ip}" = "" ] ) || [ "${ip}" = "0.0.0.0" ] && [ "${count}" -lt "10" ]
			do
				ip="$("${get_server_public_ip_addresses_script}" "${authenticator_name}"  | ${GREP} -P "^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$")"
				private_ip="$("${get_server_private_ip_addresses_script}" "${authenticator_name}" | ${GREP} -P "^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$")"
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

		AUTHIP_PUBLIC=${ip}
		AUTHIP_PRIVATE=${private_ip}

		if [ "${authenticator_no}" = "1" ]
		then
			#Store the public and private ip addresses of the authenticator machine in the datastore for access elsewhere
			if [ "$("${list_from_datastore_script}" "config" "authenticatorpublicip/*")" != "" ]
			then
				"${delete_from_datastore_script}" "config" "authenticatorpublicip" "local"
			fi

			if [ "$("${list_from_datastore_script}" "config" "authenticatorip/*")" != "" ]
			then
				"${delete_from_datastore_script}" "config" "authenticatorip" "local"
			fi
		fi
		"${put_to_datastore_script}" "config" "${ip}" "authenticatorpublicip/" "local" "no"
		"${put_to_datastore_script}" "config" "${private_ip}" "authenticatorip/" "local" "no"

		#If the build machine is without our VPC we want the private ip address to connect with if not within the VPC we want
		#the public address to connect to
		if [ "${BUILD_MACHINE_VPC}" = "1" ]
		then
			auth_active_ip="${AUTHIP_PRIVATE}"
		elif [ "${BUILD_MACHINE_VPC}" = "0" ]
		then
			auth_active_ip="${AUTHIP_PUBLIC}"
		fi

		status "Have got the ip addresses for your authenticator (${authenticator_name})"
		status "Public IP address: ${AUTHIP_PUBLIC}"
		status "Private IP address: ${AUTHIP_PRIVATE}"

		if [ ! -d ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys ]
		then
			"${MKDIR}" -p ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys
		fi

		status "Waiting for the authenticator machine ${authenticator_name} to complete its build. If you are waiting on this for more than 10 minutes, something is likely wrong"
		status "This is the current time for your reference $(${DATE})"

		finished="0"
		alive=""
		count="0"

		probe_attempts="600"

		if [ "$(${GREP} "^${WEBSERVER_CHOICE}:source" ${BUILD_HOME}/configuration/software.dat)" != "" ] && [ "${BUILD_FROM_SNAPSHOT}" != "1" ]
		then
			status "${authenticator_name} is compiling from source, it may take a bit longer"
			probe_attempts="$((probe_attempts + 150))"
			if [ "${MOD_SECURITY}" = "1" ]
			then
				probe_attempts="$((probe_attempts + 300))"
			fi
		fi

		while [ "${alive}" != "AUTHENTICATOR_READY" ] && [ "${count}" -lt "${probe_attempts}" ]
		do
			count="$((count + 1))"
			"${SLEEP}" 2
			if ${SSH} -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS} "${SERVER_USER}@${auth_active_ip}" "/usr/bin/test -f /home/${SERVER_USER}/runtime/AUTHENTICATOR_READY"
			then
				alive="AUTHENTICATOR_READY"
			fi
		done

		if [ "${count}" = "${probe_attempts}" ]
		then
			#If we are here then the build didn't complete correctly
			finished="0"
		else
			#If we are here then we believe that the build completed correctly so the public IP address for the our authenticator machine
			#Is added to the DNS provider
			if [ "${MULTI_REGION}" = "0" ] || ( [ "${MULTI_REGION}" = "1" ] && [ "${PRIMARY_REGION}" = "1" ] )
			then
				if [ ! -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/AUTH_DNS_PRIMED ]
				then
					"${TOUCH}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/AUTH_DNS_PRIMED
					"${initialise_dns_record_script}" ${ip} "primary" ${WEBSITE_URL} "yes"
				else
					"${initialise_dns_record_script}" ${ip} "secondary" ${WEBSITE_URL} "yes"
				fi
			fi
			finished="1"
		fi

		#If $done != 1, then the authenticator didn't build properly, so, destroy the machine
		if [ "${finished}" != "1" ]
		then
			status "################################################################################################################"
			status "Hi, an authenticator server didn't seem to build correctly. I can destroy it and I can try to build a new authentication server for you"
			status "################################################################################################################"
			status "Press the <enter> key to be continue with the next attempt <ctrl - c> to exit"

			if [ "$("${is_hardcore_build_script}")" != "1" ]
			then
				read response
			fi

			#Our build failed so we don't want any ip address records stored in the S3 datastore
			#We should destroy the server also because it's hosed
			"${delete_from_datastore_script}" "config" "authenticatorpublicip" "local"
			"${delete_from_datastore_script}" "config" "authenticatorip" "local"
			"${terminate_server_script}" ${AUTHIP_PUBLIC}

			status "Probing for the termination of the failed authenticator machine so that a new one can be built"
			status "If this goes on forever, please investigate"
			#Wait until we are sure that the authentication server is destroyed because of a faulty build
			while [ "$("${number_of_servers_script}" "auth-${REGION}-${BUILD_IDENTIFIER}" 2>/dev/null)" != "0" ]
			do
				"${SLEEP}" 5
			done
		else
			#Happy days, if we are here then we are confident that an authentication server built correctly
			status "An authentication server (${authenticator_name}) has built correctly ($(${DATE})) and is accepting connections"
		fi
	else
		#An authentication server is already running in the current region ask if we can use that one
		status "It looks like you already have an authenticator running in your specified region"
		status "The authenticator you are asking me to build looks like it's excess to the configured requirements"
		status "Will not be creating authenticator"
		"${TOUCH}" /tmp/END_IT_ALL
		finished="1"
	fi
done

#If we get to here then we know that the authentication server didn't build properly after multiple attempts, so report it and exit
if [ "${counter}" = "5" ]
then
	status "The infrastructure failed to intialise because of a build problem, please investigate, correct and rebuild"
	"${TOUCH}" /tmp/END_IT_ALL
fi
