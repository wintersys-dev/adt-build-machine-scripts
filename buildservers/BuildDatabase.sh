#!/bin/sh
#: Name:        BuildDatabase.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (BuildDatabase.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       BuildDatabase.sh [options]
#:              BuildDatabase.sh [-h|--help]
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
number_of_servers_script="${BUILD_HOME}/services/server/NumberOfServers.sh"
provision_server_script="${BUILD_HOME}/services/server/ProvisionServer.sh"
is_instance_running_script="${BUILD_HOME}/services/server/IsInstanceRunning.sh"
get_server_public_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPublicIPAddresses.sh"
get_server_private_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPrivateIPAddresses.sh"
set_variable_value_script="${BUILD_HOME}/helpers/services/SetVariableValue.sh"
list_from_datastore_script="${BUILD_HOME}/services/datastore/operations/ListFromDatastore.sh"
delete_from_datastore_script="${BUILD_HOME}/services/datastore/operations/DeleteFromDatastore.sh"
put_to_datastore_script="${BUILD_HOME}/services/datastore/operations/PutToDatastore.sh"
is_hardcore_build_script="${BUILD_HOME}/helpers/services/IsHardcoreBuild.sh"
terminate_server_script="${BUILD_HOME}/services/server/TerminateServer.sh"

finished="0" #If the build succeeds, this will be set to 1
counter="0" #This counts up how many build attempts there has been

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

status () {
	"${log_status_messages_script}" "${1}" "cyan"
}

status ""
status ""
status ""
status "#########################DATABASE BUILD MESSAGES ARE IN CYAN#######################"

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
DATABASE_INSTALLATION_TYPE="$("${get_variable_value_script}" DATABASE_INSTALLATION_TYPE)"
WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"
REGION="$("${get_variable_value_script}" REGION)"
BUILDOS="$("${get_variable_value_script}" BUILDOS)"
BUILDOS_VERSION="$("${get_variable_value_script}" BUILDOS_VERSION)"
DB_SERVER_TYPE="$("${get_variable_value_script}" DB_SERVER_TYPE)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
INFRASTRUCTURE_REPOSITORY_OWNER="$("${get_variable_value_script}" INFRASTRUCTURE_REPOSITORY_OWNER)"
BASELINE_DB_REPOSITORY="$("${get_variable_value_script}" BASELINE_DB_REPOSITORY)"
SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
WEBSITE_IDENTIFIER="$(${ECHO} ${WEBSITE_URL} | ${SED} 's/\./-/g')"
ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"

SERVER_USER="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER)"
SERVER_USER_PASSWORD="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSERPASSWORD)"

OPTIONS="-o ConnectTimeout=10 -o ConnectionAttempts=5 -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no "
BUILD_KEY="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER}"
SUDO="DEBIAN_FRONTEND=noninteractive ${ECHO} ${SERVER_USER_PASSWORD} | ${SUDO} -S "

store_config_value_script="/home/${SERVER_USER}/utilities/config/StoreConfigValue.sh"

#If we are done then we can stop otherwise retry up to 5 times
while [ "${finished}" != "1" ] && [ "${counter}" -lt "5" ] && [ "${DATABASE_INSTALLATION_TYPE}" != "None" ]
do
	counter="$((counter + 1))"
	status "OK... building a database server. This is attempt ${counter} of 5"

	#Make sure a database is not already running
	if [ "$("${number_of_servers_script}" "db-${REGION}-${BUILD_IDENTIFIER}" 2>/dev/null)" -eq "0" ]
	then
		ip=""
		#Create an identifier from our the user name we allocated to identify the database server
		RND="$(${ECHO} ${SERVER_USER} | ${FOLD} -w 4 | ${HEAD} -n 1)"
		database_name="db-${REGION}-${BUILD_IDENTIFIER}-${RND}"

		status "Initialising a new server machine, please wait......"

		server_started="0"
		while [ "${server_started}" = "0" ]
		do
			count="0"
			#Actually spin up the machine we are going to build on
			"${provision_server_script}" "${DB_SERVER_TYPE}" "${database_name}" "adt-database"

			if [ "$?" != "0" ]
			then
				status "Could not create database machine"
				"${TOUCH}" /tmp/END_IT_ALL
			fi

			status "Interrogating for database instance being available....if this goes on forever there is a problem"
			count="0"

			while [ "$("${is_instance_running_script}" "${database_name}")" != "running" ] && [ "${count}" -lt "120" ]
			do
				"${SLEEP}" 1
				count="$((count + 1))"
			done

			if [ "${count}" = "120" ]
			then
				status "Machine ${database_name} didn't provision correctly"
				"${TOUCH}" /tmp/END_IT_ALL
			fi

			status "Database type VPS instance is now available"

			#Check that the server has been assigned its IP addresses and that they are active
			ip=""
			private_ip=""
			count="0"

			status "Interrogating for database ip address....."

			while ( [ "${ip}" = "" ] || [ "${private_ip}" = "" ] ) && [ "${count}" -lt "10" ]
			do
				ip="$("${get_server_public_ip_addresses_script}" "${database_name}"  | ${GREP} -P "^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$")"
				private_ip="$("${get_server_private_ip_addresses_script}" "${database_name}"  | ${GREP} -P "^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$")"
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
				status "Haven't been able to start your server, I will try again....."
			fi
		done

		DBIP_PUBLIC="${ip}"
		DBIP_PRIVATE="${private_ip}"
		DB_IDENTIFIER="$("${get_variable_value_script}" DB_IDENTIFIER)"

		#Record the database IP address for later reference if this is a self managed database rather than a DB managed by a cloudhost
		if [ "${DB_IDENTIFIER}" = "self-managed" ]
		then
			"${set_variable_value_script}" "DB_IDENTIFIER=${DBIP_PRIVATE}"
		fi

		#Add the IP addresse of the database server to the S3 datastore
		if [ "$("${list_from_datastore_script}" "config" "databasepublicip/*")" != "" ]
		then
			"${delete_from_datastore_script}" "config" "databasepublicip" "local"
		fi
		if [ "$("${list_from_datastore_script}" "config" "databaseip/*")" != "" ]
		then
			"${delete_from_datastore_script}" "config" "databaseip" "local"
		fi
		"${put_to_datastore_script}" "config" "${ip}" "databasepublicip/" "local" "no"
		"${put_to_datastore_script}" "config" "${private_ip}" "databaseip/" "local" "no"

		#If the build machine is attached to the VPC we want the private IP address if it isn't we want the public one
		if [ "${BUILD_MACHINE_VPC}" = "1" ]
		then
			db_active_ip="${DBIP_PRIVATE}"
		elif [ "${BUILD_MACHINE_VPC}" = "0" ]
		then
			db_active_ip="${DBIP_PUBLIC}"
		fi

		#Store the IP addresses on the filesystem of the build machine in case we need to reference them

		for dbip_file in "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ips/DBIP:"*
		do
			if [ -f "${dbip_file}" ]
			then
				${RM} ${dbip_file}
				break
			fi
		done

		for db_private_ip_file in "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ips/DBPRIVATEIP:"*
		do
			if [ -f "${db_private_ip_file}" ]
			then
				${RM} ${db_private_ip_file}
				break
			fi
		done

		if [ ! -d ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ips ]
		then
			"${MKDIR}" -p ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ips
		fi

		"${TOUCH}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ips/DBIP:${DBIP_PUBLIC}
		"${TOUCH}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ips/DBPRIVATEIP:${DBIP_PRIVATE}

		#We create an ip mask for our server this is used when we set access privileges and so on within the database
		#and we want to allow access from machines on our private network
		IP_MASK=$(printf '%s\n' "${DBIP_PRIVATE}" | "$GREP" -oE '[0-9]{1,3}\.[0-9]{1,3}' | "$HEAD" -n 1)
		IP_MASK=${IP_MASK}".%.%"

		status "Have got the ip addresses for your database (${database_name})"
		status "Public IP address: ${DBIP_PUBLIC}"
		status "Private IP address: ${DBIP_PRIVATE}"

		if [ ! -d ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys ]
		then
			"${MKDIR}" -p ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys
		fi

	#	if [ "${BASELINE_DB_REPOSITORY}" != "" ]
#		then
#		    "${SSH}" -q -p "${SSH_PORT}" ${OPTIONS}  -i "${BUILD_KEY}" "${SERVER_USER}@${db_active_ip}" "${CUSTOM_USER_SUDO} ${store_config_value_script} 'BASELINEDBREPOSITORY' '${BASELINE_DB_REPOSITORY}'"
#		fi

		status "Waiting for the database machine ${database_name} to complete its build. If you are waiting on this for more than 10 minutes, something is likely wrong"
		status "This is the current time for your reference $("${DATE}")"

		#Check that the database is built and ready for action
		finished="0"
		alive=""
		count="0"
		while [ "${alive}" != "DATABASE_READY" ] && [ "${count}" -lt "300" ]
		do
			count="`${EXPR} ${count} + 1`"
			"${SLEEP}" 2
			if ${SSH} -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS} "${SERVER_USER}@${db_active_ip}" "/usr/bin/test -f /home/${SERVER_USER}/runtime/DATABASE_READY"
			then
				alive="DATABASE_READY"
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
			#If we are here then it means we didn't build successfully and we will have to try again
			status "###########################################################################################################################"
			status "Hi, a database server didn't seem to build correctly. I can destroy it and try again to build a new database server for you"
			status "###########################################################################################################################"
			status "Press the <enter> key to be continue with the next attempt <ctrl - c> to exit"

			if [ "$("${is_hardcore_build_script}")" != "1" ]
			then
				read response
			fi

			#We failed so we don't want the IP addresses in our datastore
			"${delete_from_datastore_script}" "config" "databasepublicip" "local"
			"${delete_from_datastore_script}" "config" "databaseip" "local"
			"${terminate_server_script}" ${DBIP_PUBLIC}

			#Wait until we are sure that the database server(s) are destroyed because of a faulty build
			status "Probing for the termination of the failed database machine so that a new one can be built"
			status "If this goes on forever, please investigate"
			while [ "$("${number_of_servers_script}" "db-${REGION}-${BUILD_IDENTIFIER}" 2>/dev/null)" != "0" ]
			do
				"${SLEEP}" 5
			done
			count1="$((count1 - 1))"
		else
			#Happy days, if we are here, then it means that the database server is believed to have been built correctly
			status "A database server (${database_name}) has built correctly ($(${DATE})) and is accepting connections"
		fi
	else
		#A datatbase server is already running
		status "It looks like you already have a database running in your specified region"
		status "The database you are asking me to build looks like it's excess to the configured requirements"
		status "Will not be creating database"
		"${TOUCH}" /tmp/END_IT_ALL
		finished="1"
	fi
done

#If we get to here then we know that the database hasn't built correctly after several attmepts, so report it and exit
if [ "${counter}" = "5" ]
then
	status "The infrastructure failed to intialise because of a build problem, please investigate, correct and rebuild"
	"${TOUCH}" /tmp/END_IT_ALL
fi
