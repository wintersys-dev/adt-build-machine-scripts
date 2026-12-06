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
	exit 1
fi

#########################################################################################################
#If you are deploying to digitalocean provide a setting with the following format in your template
#DATABASE_DBaaS_INSTALLATION_TYPE="MySQL:DBAAS:<cluster_engine>:<cluster_region>:<cluster_nodes>:<cluster_size>:<cluster_version>:<cluster_name>:<db_name>:<db_username>:<db_password>:<vpc_id>"
#DATABASE_DBaaS_INSTALLATION_TYPE="MySQL:DBAAS:mysql:lon1:1:db-s-1vcpu-1gb:8:testdbcluster1:testdb1:testuser1:testpassword1:e265abcb-1295-1d8b-af36-0129f89456c2"
#DATABASE_DBaaS_INSTALLATION_TYPE="Postgres:DBAAS:pg:lon1:1:db-s-1vcpu-1gb:17:testdbcluster1:testdb1:testuser1:testpassword1:e265abcb-1295-1d8b-af36-0129f89456c2"
#########################################################################################################

#If we are here then this is a digital ocean deployment
if [ "$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${GREP} DBAAS)" != "" ]
then
	#Extract all our configuration values from the DATABASE_DBaaS_INSTALLATION_TYPE setting
	database_details="$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${SED} 's/^.*DBAAS://g')"
	cluster_engine="$(${ECHO} ${database_details} | ${AWK} -F':' '{print $1}')"
	cluster_region="$(${ECHO} ${database_details} | ${AWK} -F':' '{print $2}')"
	cluster_nodes="$(${ECHO} ${database_details} | ${AWK} -F':' '{print $3}')"
	cluster_size="$(${ECHO} ${database_details} | ${AWK} -F':' '{print $4}')"
	cluster_version="$(${ECHO} ${database_details} | ${AWK} -F':' '{print $5}')"
	cluster_name="$(${ECHO} ${database_details} | ${AWK} -F':' '{print $6}')"
	db_name="$(${ECHO} ${database_details} | ${AWK} -F':' '{print $7}')"
	db_username="$(${ECHO} ${database_details} | ${AWK} -F':' '{print $8}')"
	db_password="$(${ECHO} ${database_details} | ${AWK} -F':' '{print $9}')"
	adt_vpc="$(${ECHO} ${database_details} | ${AWK} -F':' '{print $10}')"

	status "Configuring database cluster ${cluster_name}, please wait..."

	#see if a cluster id already exists for the cluster name we have been given
	cluster_id1="$(/usr/local/bin/doctl databases list -o json | ${JQ} -r '.[] | select (.name == "'${cluster_name}'" and .engine == "'${cluster_engine}'").id')"
	cluster_id="$(/usr/local/bin/doctl databases list -o json | ${JQ} -r '.[] | select (.name == "'${cluster_name}'").id')"

	if [ "${cluster_id1}" = "" ] && [ "${cluster_id}" != "" ]
	then
		status "A cluster with the name ${cluster_name} exists for a different database engine. You are trying to deploy with a ${cluster_engine} engine"
		status "Please choose a different name by updating your template with a distinct name for the new cluster you are trying to deploy"
		exit 1
	fi
	if [ "${cluster_id}" = "" ]
	then
		#if the cluster doesn't exist we need to create one, so, we are here
		if [ "${DB_INSTALL_MODE}" = "0" ] || [ "${DB_INSTALL_MODE}" = "2" ]
		then
			status "You must have DB_INSTALL_MODE set to 1 for a newly provisioned database"
			status "Do want me to set DB_INSTALL_MODE to '1' so that the build will continue (Y|y) otherwise I will have to exit"
			response="Y"

			if [ "`"${is_hardcore_build_script}"`" != "1" ]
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

		status "Creating the database cluster ${cluster_name}"

		/usr/local/bin/doctl databases create ${cluster_name} --engine ${cluster_engine} --region ${cluster_region}  --num-nodes ${cluster_nodes} --size ${cluster_size} --version ${cluster_version} --private-network-uuid ${adt_vpc}

		if [ "$?" != "0" ]
		then
			status "I had trouble creating the database cluster will have to exit....."
			exit 1
		fi
	fi

	#The cluster takes a while to provision, so, wait on it
	while [ "${cluster_id}" = "" ]
	do
		status "Trying to obtain cluster id for the ${cluster_name} cluster..."
		cluster_id="$(/usr/local/bin/doctl databases list -o json | ${JQ} -r '.[] | select (.name == "'${cluster_name}'").id')"
		"${SLEEP}" 30
	done

	status "Probing for the database cluster ${cluster_name} to reach online status - Please Wait...."

	while [ "$(/usr/local/bin/doctl databases list -o json | ${JQ} -r '.[] | select (.name == "'${cluster_name}'" and .engine == "'${cluster_engine}'").status')" != "online" ]
	do
		"${SLEEP}" 5
	done

	status "######################################################################################################################################################"
	status "I have detected that your database cluster has provisioned"
	status "You might want to check that a database cluster called ${cluster_name} with a database ${db_name} is present using your Digital Ocean gui system"
	status "######################################################################################################################################################"
	status "Press <enter> when you are satisfied"

	if [ "$("${is_hardcore_build_script}")" != "1" ]
	then
		read x
	fi

	#Allow connections from machines that are in the same VPC as the database cluster
	if [ "$(/usr/local/bin/doctl database firewalls list ${cluster_id} -o json | ${JQ} -r '.[] | select (.value == "'${VPC_IP_RANGE}'").id')" = "" ]
	then
		/usr/local/bin/doctl databases firewalls append ${cluster_id} --rule ip_addr:${VPC_IP_RANGE}
	fi

	#have we actioned a MySQL or a Postgres database engine type
	if [ "${cluster_engine}" = "mysql" ]
	then
		export DATABASE_DBaaS_INSTALLATION_TYPE="MySQL"
	elif [ "${cluster_engine}" = "postgres" ]
	then
		export DATABASE_DBaaS_INSTALLATION_TYPE="Postgres"
	fi

	#gather together all the configuration properties of our database cluster
	export DATABASE_INSTALLATION_TYPE="DBaaS"
	export DATABASE_DBaaS_INSTALLATION_TYPE="${DATABASE_DBaaS_INSTALLATION_TYPE}:${cluster_id}"
	export DB_IDENTIFIER="private-$(/usr/local/bin/doctl databases connection ${cluster_id} -o json | ${JQ} -r '.host')"
	export DB_USERNAME="doadmin"
	#export DB_USERNAME="$(/usr/local/bin/doctl databases connection ${cluster_id} -o json | /usr/bin/jq -r '.user')"
	export DB_PASSWORD="$(/usr/local/bin/doctl databases user get ${cluster_id} doadmin -o json | ${JQ} -r '.[].password')"
	export DB_NAME="${db_name}"
	export DB_PORT="$(/usr/local/bin/doctl -o json databases connection ${cluster_id} | ${JQ} -r '.port')"

	# record a certificate in case we ever need it
	/usr/local/bin/doctl databases get-ca ${cluster_id} > ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/DBaaS_CERT
fi
