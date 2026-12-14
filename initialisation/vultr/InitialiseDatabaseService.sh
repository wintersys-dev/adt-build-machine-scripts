#!/bin/sh
#: Name:        InitialiseDatabaseService.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (InitialiseDatabaseService.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseDatabaseService.sh [options]
#:              InitialiseDatabaseService.sh [-h|--help]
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
is_hardcore_build_script="${BUILD_HOME}/helpers/services/IsHardcoreBuild.sh"

status () {
	"${log_status_messages_script}" "${1}"
}

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

DATABASE_DBaaS_INSTALLATION_TYPE="$("${get_variable_value_script}" DATABASE_DBaaS_INSTALLATION_TYPE)"
CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
DATABASE_INSTALLATION_TYPE="$("${get_variable_value_script}" DATABASE_INSTALLATION_TYPE)"
DB_INSTALL_MODE="$("${get_variable_value_script}" DB_INSTALL_MODE)"
VPC_IP_RANGE="$("${get_variable_value_script}" VPC_IP_RANGE)"
DB_PORT="$("${get_variable_value_script}" DB_PORT)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
REGION="$("${get_variable_value_script}" REGION)"
BUILD_FROM_SNAPSHOT="$("${get_variable_value_script}" BUILD_FROM_SNAPSHOT)"
MULTI_REGION="$("${get_variable_value_script}" MULTI_REGION)"
PRIMARY_REGION="$("${get_variable_value_script}" PRIMARY_REGION)"
DBaaS_PUBLIC_ENDPOINT="$("${get_variable_value_script}" DBaaS_PUBLIC_ENDPOINT)"
DNS_CHOICE="$("${get_variable_value_script}" DNS_CHOICE)"
DEPLOYMENT_MODE="$("${get_variable_value_script}" DEPLOYMENT_MODE)"
WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"

if [ "${DEPLOYMENT_MODE}" = "DEVELOPMENT" ] && [ "${DATABASE_INSTALLATION_TYPE}" = "DBaaS" ]
then
	status "You are attempting to provision a managed database in development mode, this isn't supported you need to redeploy in production mode"
	"${TOUCH}" /tmp/END_IT_ALL
fi

#########################################################################################################
#If you are deploying to vultr provide a setting with the following format in your template
#DATABASE_DBaaS_INSTALLATION_TYPE="MySQL:DBAAS:mysql:8:lhr:vultr-dbaas-hobbyist-cc-1-25-1:testdb:testuser1:testpassword1:TestDatabase:2fb13fd1-3145-3127-7132-13f28f1912c1"
#DATABASE_DBaaS_INSTALLATION_TYPE="Postgres:DBAAS:pg:17:lhr:vultr-dbaas-hobbyist-cc-1-25-1:testdb:testuser1:testpassword1:TestDatabase:2fb13fd1-3145-3127-7132-13f28f1912c1"
#########################################################################################################

#If we are here then this is a vultr database build
if [ "$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${GREP} DBAAS)" != "" ]
then
	#extract the database's configuration detaila from DATABASE_DBaaS_INSTALLATION_TYPE
	database_type=$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${AWK} -F':' '{print $1}')
	label=$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${AWK} -F':' '{print $10}')
	engine=$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${AWK} -F':' '{print $3}')
	engine_version=$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${AWK} -F':' '{print $4}')
	db_region=$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${AWK} -F':' '{print $5}')
	machine_type=$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${AWK} -F':' '{print $6}')
	db_name=$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${AWK} -F':' '{print $7}')
	db_username=$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${AWK} -F':' '{print $8}')
	db_password=$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${AWK} -F':' '{print $9}')
	vpc_id=$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${AWK} -F':' '{print $11}')

	#See if an existing cluster is available
	cluster_id=$("$VULTR" database list -o json | "$JQ" -r --arg lbl "${label}" --arg eng "${engine}" '.databases[] | select(.label == $lbl and .database_engine == $eng).id')

	new=""
	if [ "${cluster_id}" = "" ]
	then
		#There was no existing cluster, so create one
		if [ "${DB_INSTALL_MODE}" = "0" ] || [ "${DB_INSTALL_MODE}" = "2" ]
		then
			status "You must have DB_INSTALL_MODE set to 1 for a newly provisioned database"
			status "Do want me to set DB_INSTALL_MODE to '1' so that the build will continue (Y|y) otherwise I will have to exit"
			response="Y"
			if [ "$("$is_hardcore_build_script")" != "1" ]			
			then
				read response
			fi
			if [ "${response}" = "y" ] || [ "${response}" = "Y" ]
			then
				DB_INSTALL_MODE="1"
			else
				status "Can't continue with installation, DB_INSTALL_MODE not set as required"
				exit 1
			fi
		fi

		status "Creating  database ${label}, with engine: ${engine}, in region: ${db_region} and at size: ${machine_type} please wait..."
		"${VULTR}" database create --database-engine="${engine}" --database-engine-version="${engine_version}" --region="${db_region}" --plan="${machine_type}" --label="${label}" --vpc-id="${vpc_id}"

		if [ "$?" = "0" ]
		then
			new="newly provisioned"
		fi
	else
		new="previously existing"
	fi

	#Wait fot the cluster to be online
	while [ "${cluster_id}" = "" ]
	do
		cluster_id="$(${VULTR} database list -o json | ${JQ} -r '.databases[] | select (.label == "'${label}'").id')"
		"${SLEEP}" 10
		status "Waiting for your new database cluster to be reponsive and online"
	done

	status "A ${new} database cluster is available with id ${cluster_id}"

	#Take a not of all our configuration settings
	export DB_USERNAME="$(${VULTR} database list -o json | ${JQ} -r '.databases[] | select (.id == "'${cluster_id}'").user')"
	export DB_PASSWORD="$(${VULTR} database list -o json | ${JQ} -r '.databases[] | select (.id == "'${cluster_id}'").password')"
	export DB_IDENTIFIER="$(${VULTR} database list -o json | ${JQ} -r '.databases[] | select (.id == "'${cluster_id}'").host')"
	export DB_PORT="$(${VULTR} database list -o json | ${JQ} -r '.databases[] | select (.id == "'${cluster_id}'").port')"
	export DB_NAME="${db_name}"

	#Allow connections from our VPC alone
	"${VULTR}" database update ${cluster_id} --trusted-ips "${VPC_IP_RANGE}"

	status "...Waiting for the database to be in a running state"
	while [ "$(${VULTR} database list -o json | ${JQ} -r '.databases[] | select ( .label == "'${label}'" and .database_engine == "'${engine}'").status')" != "Running" ]
	do
		"${SLEEP}" 10
	done
fi
