#!/bin/sh
#: Name:        InitialiseDatabaseService.sh
#: Purpose:     This is a script which enables you to shortcut the deployment of DBaaS systems
#:              when using the hardcore or expedited build. You do it by setting the DATABASE_DBaaS_INSTALLATION_TYPE
#:              variable in the way described for each provider. When set as described for your provider,
#:              when you make the deployment this script will try and spin up a DBaaS system and use that.
#:              Alternatively you can pre-provision your DBaaS database using the GUI system if you don't want to wait
#:              for it to provision whilst the script is running (which for some providers can take a bit of time)
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseDatabaseService.sh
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
#set -x

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
list_from_datastore_script="${BUILD_HOME}/services/datastore/operations/ListFromDatastore.sh"
get_from_datastore_script="${BUILD_HOME}/services/datastore/operations/GetFromDatastore.sh"
is_hardcore_build_script="${BUILD_HOME}/helpers/services/IsHardcoreBuild.sh"
mount_datastore_script="${BUILD_HOME}/services/datastore/operations/MountDatastore.sh"
put_to_datastore_script="${BUILD_HOME}/services/datastore/operations/PutToDatastore.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

status () {
	"${log_status_messages_script}" "${1}"
}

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

#If we are here then this is an exoscale deployment
if [ "$("${ECHO}" "${DATABASE_DBaaS_INSTALLATION_TYPE}" | "${GREP}" DBAAS)" != "" ]
then
	database_details="$("${ECHO}" "${DATABASE_DBaaS_INSTALLATION_TYPE}" | "${SED}" 's/^.*DBAAS://g')"
	database_engine="$("${ECHO}" "${database_details}" | "${AWK}" -F':' '{print $1}')"
	database_region="$("${ECHO}" "${database_details}" | "${AWK}" -F':' '{print $2}')"
	database_size="$("${ECHO}" "${database_details}" | "${AWK}" -F':' '{print $3}')"
	db_name="$("${ECHO}" "${database_details}" | "${AWK}" -F':' '{print $4}')"
	db_username="$("${ECHO}" "${database_details}" | "${AWK}" -F':' '{print $5}')"
	db_password="$("${ECHO}" "${database_details}" | "${AWK}" -F':' '{print $6}')"

	if [ ! -f "${BUILD_HOME}/runtime/${CLOUDHOST}/.DBAAS_CREDENTIALS" ]
	then
		if [ "$("${list_from_datastore_script}" "dbaas" ".DBAAS_CREDENTIALS")" != "" ]
		then
			"${get_from_datastore_script}" "dbaas" ".DBAAS_CREDENTIALS" "${BUILD_HOME}/runtime/${CLOUDHOST}"
		fi
	fi
	existing_db_name="$("${EXO}" dbaas list -O json | "${JQ}" -r '.[] | select (.name=="'"${db_name}"'" and .type=="'"${database_engine}"'").name')"
	new=""
	if [ "${existing_db_name}" = "" ]
	then
		if [ "${DB_INSTALL_MODE}" = "0" ] || [ "${DB_INSTALL_MODE}" = "2" ]
		then
			status "You must have DB_INSTALL_MODE set to 1 for a newly provisioned database"
			status "Do want me to set DB_INSTALL_MODE to '1' so that the build will continue (Y|y) otherwise I will have to exit"
			response="Y"
			if [ "$("${is_hardcore_build_script}")" != "1" ]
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

		admin_username="adt-dbadmin"
		admin_password="$("${OPENSSL}" rand -base64 32 | "${TR}" -cd 'a-zA-Z0-9' | "${CUT}" -b 1-12)"

		if [ -f "${BUILD_HOME}/runtime/${CLOUDHOST}/.DBAAS_CREDENTIALS" ]
		then
			"${CP}" "${BUILD_HOME}/runtime/${CLOUDHOST}/.DBAAS_CREDENTIALS" "${BUILD_HOME}/runtime/${CLOUDHOST}/.DBAAS_CREDENTIALS.$$"
		fi

		"${ECHO}" "DB ADMIN USERNAME: ${admin_username}" > "${BUILD_HOME}/runtime/${CLOUDHOST}/.DBAAS_CREDENTIALS"
		"${ECHO}" "DB ADMIN PASSWORD: ${admin_password}" >> "${BUILD_HOME}/runtime/${CLOUDHOST}/.DBAAS_CREDENTIALS"

		"${mount_datastore_script}" "dbaas" "distributed"
		"${put_to_datastore_script}" "dbaas" "${BUILD_HOME}/runtime/${CLOUDHOST}/.DBAAS_CREDENTIALS" "root" "distributed" "no"

		status "Creating database ${db_name}, with engine: ${database_engine}, in region: ${database_region} and at size: ${database_size} please wait..."
		if [ "${database_engine}" = "mysql" ]
		then
			"${EXO}" dbaas create "${database_engine}" "${database_size}" "${db_name}" --zone "${database_region}" --mysql-admin-username "${admin_username}" --mysql-admin-password "${admin_password}"
		elif [ "${database_engine}" = "pg" ]
		then
			"${EXO}" dbaas create "${database_engine}" "${database_size}" "${db_name}" --zone "${database_region}" --pg-admin-username "${admin_username}" --pg-admin-password "${admin_password}"
		fi

		if [ "$?" = "0" ]
		then
			new="newly provisioned"
		fi
	else
		new="previously existing"
		admin_username="$("${GREP}" "USERNAME" "${BUILD_HOME}/runtime/${CLOUDHOST}/.DBAAS_CREDENTIALS" | "${AWK}" '{print $NF}')"
		admin_password="$("${GREP}" "PASSWORD" "${BUILD_HOME}/runtime/${CLOUDHOST}/.DBAAS_CREDENTIALS" | "${AWK}" '{print $NF}')"
	fi

	status "Waiting for your new database cluster to be responsive and online (this may take a little while)"
	while [ "$("${EXO}" dbaas show "${db_name}" -O json | "${JQ}" -r 'select (.name == "'"${db_name}"'" and .type=="'"${database_engine}"'").state')" != "running" ]
	do
		"${SLEEP}" 10
	done

	status ""
	status "Database with name ${db_name} is now running"
	status ""

	export DB_USERNAME="${admin_username}"
	export DB_PASSWORD="${admin_password}"
	export DATABASE_INSTALLATION_TYPE="DBaaS"
	export DB_IDENTIFIER="$("${EXO}" -O json dbaas show --zone "${database_region}" "${db_name}" | "${JQ}" -r ".${database_engine}.uri_params.host")"
	export DB_NAME="${db_name}"
	export DB_PORT="$("${EXO}" -O json dbaas show --zone "${database_region}" "${db_name}" | "${JQ}" -r ".${database_engine}.uri_params.port")"
	export DATABASE_REGION="${database_region}"

	status "Please go to the Exoscale GUI system of your new database and switch off 'STRICT_ALL_TABLES' and 'sql_require_primary_key'"
	status "Press <enter> once this is done, failure to do this could result in a blocked/failed installation"
	read x

	"${EXO}" dbaas ca-certificate > "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/DBaaS_CERT"
fi
