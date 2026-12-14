#!/bin/sh
#: Name:        BuildReverseProxy.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (BuildReverseProxy.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       BuildReverseProxy.sh [options]
#:              BuildReverseProxy.sh [-h|--help]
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
	"${log_status_messages_script}" "${1}" "green"
}

status ""
status ""
status ""
status "#########################REVERSE PROXY BUILD MESSAGES ARE IN GREEN#######################"

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
REGION="$("${get_variable_value_script}" REGION)"
ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"
BUILDOS="$("${get_variable_value_script}" BUILDOS)"
BUILDOS_VERSION="$("${get_variable_value_script}" BUILDOS_VERSION)"
RP_SERVER_TYPE="$("${get_variable_value_script}" RP_SERVER_TYPE)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"
NO_REVERSE_PROXIES="$("${get_variable_value_script}" NO_REVERSE_PROXIES)"
WEBSERVER_CHOICE="$("${get_variable_value_script}" WEBSERVER_CHOICE)"
AUTHENTICATOR_TYPE="$("${get_variable_value_script}" AUTHENTICATOR_TYPE)"
MOD_SECURITY="$("${get_variable_value_script}" MOD_SECURITY)"
SERVER_USER="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER)"
SERVER_USER_PASSWORD="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSERPASSWORD)"

BUILD_KEY="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER}"
OPTIONS="-o ConnectTimeout=10 -o ConnectionAttempts=5 -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no "
SUDO="DEBIAN_FRONTEND=noninteractive ${ECHO} ${SERVER_USER_PASSWORD} | ${SUDO} -S "

if [ -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/PRIMARY_DNS_SET ]
then
	"${RM}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/PRIMARY_DNS_SET
fi

#If "finished" is set to 1, then we know that a reverse proxy server has been successfully built and is running.
#Try up to 5 times if the reverse proxy is failing to complete its build
while [ "${finished}" != "1" ] && [ "${counter}" -lt "5" ]
do
	counter="$((counter + 1))"
	reverse_proxy_no="${1}"

	status "OK... Building an reverse proxy ${reverse_proxy_no}. This is the ${counter} attempt of 5"

	#Check if there is an reverse proxy already running. If there is, then skip building the reverse proxy
	if [ "${reverse_proxy_no}" -le "${NO_REVERSE_PROXIES}" ]
	then
		ip=""
		#Construct a unique name for this reverse proxy server
		RND="$(${ECHO} ${SERVER_USER} | ${FOLD} -w 4 | ${HEAD} -n 1)"
		reverseproxy_name="NO-${reverse_proxy_no}-rp-${REGION}-${BUILD_IDENTIFIER}-${RND}"

		status "Initialising a new server machine, please wait......"

		server_started="0"
		while [ "${server_started}" = "0" ]
		do
			count="0"
			#Actually start the server machine. Following this, there will be an active machine instance running on your cloud provider
			"${provision_server_script}" "${RP_SERVER_TYPE}" "${reverseproxy_name}" "adt-reverseproxy"

			if [ "$?" != "0" ]
			then
				status "Could not create reverse proxy machine"
				"${TOUCH}" /tmp/END_IT_ALL
			fi

			status "Interrogating for reverse proxy instance being available....if this goes on forever there is a problem"
			count="0"
			while [ "$("${is_instance_running_script}" "${reverseproxy_name}")" != "running" ] && [ "${count}" -lt "120" ]
			do
				"${SLEEP}" 5
				count="$((count + 1))"
			done

			if [ "${count}" = "120" ]
			then
				status "Machine ${reverseproxy_name} didn't provision correctly"
				"${TOUCH}" /tmp/END_IT_ALL
			fi

			status "Reverse Proxy type VPS instance is now available"

			#Check that the server has been assigned its IP addresses and that they are active
			ip=""
			private_ip=""
			count="0"

			status "Interrogating for reverse proxy ip address....."

			#Keep trying until we get the ip addresses of our new machine, both public and private ips
			while ( [ "${ip}" = "" ] || [ "${private_ip}" = "" ] ) || [ "${ip}" = "0.0.0.0" ] && [ "${count}" -lt "10" ]
			do
				ip="$("${get_server_public_ip_addresses_script}" "${reverseproxy_name}" | ${GREP} -P "^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$")"
				private_ip="$("${get_server_private_ip_addresses_script}" "${reverseproxy_name}"  | ${GREP} -P "^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$")"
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

		#Store the public and private ip addresses of the reverse proxy machine in the datastore for access elsewhere
		if [ "${reverse_proxy_no}" = "1" ]
		then
			if [ "$("${list_from_datastore_script}" "config" "reverseproxypublicips/*")" != "" ]
			then
				"${delete_from_datastore_script}" "config" "reverseproxypublicips" "local"
			fi

			if [ "$("${list_from_datastore_script}" "config" "reverseproxyips/*")" != "" ]
			then
				"${delete_from_datastore_script}" "config" "reverseproxyips" "local"
			fi
		fi
		"${put_to_datastore_script}" "config" "${ip}" "reverseproxypublicips/" "local" "no"
		"${put_to_datastore_script}" "config" "${private_ip}" "reverseproxyips/" "local" "no"

		#If the build machine is without our VPC we want the private ip address to connect with if not within the VPC we want
		#the public address to connect to
		if [ "${BUILD_MACHINE_VPC}" = "1" ]
		then
			rp_active_ip="${private_ip}"
		elif [ "${BUILD_MACHINE_VPC}" = "0" ]
		then
			rp_active_ip="${ip}"
		fi

		status "Have got the ip addresses for your reverse proxy (${reverseproxy_name})"
		status "Public IP address: ${ip}"
		status "Private IP address: ${private_ip}"

		if [ ! -d ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys ]
		then
			"${MKDIR}" -p ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys
		fi

		status "Waiting for the reverse proxy machine ${reverseproxy_name} to complete its build. If you are waiting on this for more than 10 minutes, something is likely wrong"
		status "This is the current time for your reference $(${DATE})"

		finished="0"
		alive=""
		count="0"

		probe_attempts="600"

		if [ "$(${GREP} "^${WEBSERVER_CHOICE}:source" ${BUILD_HOME}/configuration/software.dat)" != "" ]
		then
			probe_attempts="$((probe_attempts + 150))"
			if [ "${MOD_SECURITY}" = "1" ]
			then
				probe_attempts="$((probe_attempts + 300))"
			fi
		fi

		while [ "${alive}" != "REVERSEPROXY_READY" ] && [ "${count}" -lt "${probe_attempts}" ]
		do
			count="$((count + 1))"
			"${SLEEP}" 2
			if ${SSH} -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS} "${SERVER_USER}@${rp_active_ip}" "/usr/bin/test -f /home/${SERVER_USER}/runtime/REVERSEPROXY_READY"
			then
				alive="REVERSEPROXY_READY"
			fi
		done

		if [ "${count}" = "${probe_attempts}" ]
		then
			#If we are here then the build didn't complete correctly
			finished="0"
		else
			#If we are here then we believe that the build completed correctly so the public IP address for the our reverseproxy machine
			#Is added to the DNS provider
			if [ "${AUTHENTICATOR_TYPE}" = "wire-guard" ]
			then
				dns_ip="10.$("${PRINTF}" '%s\n' "${reverseproxy_name}" | "$AWK" -F'-' '{print $2}').0.1"
			else
				dns_ip="${ip}"
			fi

			if [ ! -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/RP_DNS_PRIMED ]
			then
				"${TOUCH}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/RP_DNS_PRIMED
				"${initialise_dns_record_script}" ${dns_ip} "primary" ${WEBSITE_URL} "no"
			else
				"${initialise_dns_record_script}" ${dns_ip} "secondary" ${WEBSITE_URL} "no"
			fi
			finished="1"
		fi

		#If $done != 1, then the reverse proxy didn't build properly, so, destroy the machine
		if [ "${finished}" != "1" ]
		then
			status "################################################################################################################"
			status "Hi, a reverse proxy server didn't seem to build correctly. I can destroy it and I can try to build a new reverse proxy server for you"
			status "################################################################################################################"
			status "Press the <enter> key to be continue with the next attempt <ctrl - c> to exit"

			if [ "$("${is_hardcore_build_script}")" != "1" ]
			then
				read response
			fi

			#Our build failed so we don't want any ip address records stored in the S3 datastore
			#We should destroy the server also because it's hosed

			"${delete_from_datastore_script}" "config" "reverseproxypublicips" "local"
			"${delete_from_datastore_script}" "config" "reverseproxyips" "local"

			"${terminate_server_script}" ${ip}

			status "Probing for the termination of the failed reverse proxy machine so that a new one can be built"
			status "If this goes on forever, please investigate"
			#Wait until we are sure that the reverse proxy server is destroyed because of a faulty build
			while [ "$("${number_of_servers_script}" "NO-${reverse_proxy_no}-rp-${REGION}-${BUILD_IDENTIFIER}" 2>/dev/null)" != "0" ]
			do
				"${SLEEP}" 5
			done
		else
			#Happy days, if we are here then we are confident that an reverse proxy server built correctly
			status "A reverse proxy server (${reverseproxy_name}) has built correctly ($(${DATE})) and is accepting connections"
		fi
	else
		#An reverse proxy server is already running in the current region ask if we can use that one
		status "Configured to use ${NO_REVERSE_PROXIES} reverse proxies and found ${reverse_proxy_no} running whilst trying to build more"
		status "The reverse proxy you are asking me to build looks like it's excess to the configured requirements"
		status "Will not be creating reverse proxy"
		"${TOUCH}" /tmp/END_IT_ALL
		finished="1"
	fi
done

#If we get to here then we know that the reverse proxy server didn't build properly after multiple attempts, so report it and exit
if [ "${counter}" = "5" ]
then
	status "The infrastructure failed to intialise because of a build problem, please investigate, correct and rebuild"
	"${TOUCH}" /tmp/END_IT_ALL
fi
