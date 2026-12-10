#!/bin/sh
#: Name:        ProvisionDBaaS.sh
#: Purpose:     Manages cloud DBaaS provisioning, credentials, and multi-region synchronization.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ProvisionDBaaS.sh
#:              ProvisionDBaaS.sh [-h|--help]
#:              Parameters:
#:              None       Reads database, cloudhost, and regional variables via GetVariableValue.sh.
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - SetVariableValue.sh
#:              - ${BUILD_HOME}/configuration/software.dat
#:              - ${BUILD_HOME}/services/dbaas/<cloudhost>/<tool>/<engine>/*
#:              - ${BUILD_HOME}/services/datastore/operations/*
#:              - External binaries: cat, echo, grep, cut, awk, tr, mkdir, openssl
#:              Exit Codes:
#:              0          Target database engine and context configured and exported cleanly
#:              1          Mismatched environment profiles, failed validation, or execution error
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
####################################################################################
set -e

# Resolve the toolkit root directory from the system tracking file
if [ -r /home/buildhome.dat ]
then
	BUILD_HOME="$(cat /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi

else
	"${ECHO}" "Application framework configuration file missing at /home/buildhome.dat" >&2
	exit 1
fi

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
mount_datastore_script="${BUILD_HOME}/services/datastore/operations/MountDatastore.sh"
list_from_datastore_script="${BUILD_HOME}/services/datastore/operations/ListFromDatastore.sh"
get_from_datastore_script="${BUILD_HOME}/services/datastore/operations/GetFromDatastore.sh"
delete_from_datastore_script="${BUILD_HOME}/services/datastore/operations/DeleteFromDatastore.sh"
put_to_datastore_script="${BUILD_HOME}/services/datastore/operations/PutToDatastore.sh"
set_variable_value_script="${BUILD_HOME}/helpers/services/SetVariableValue.sh"

# Route status log entries to the centralized logging utility
status()
{
	"${log_status_messages_script}" "${1}"
}

# Retrieve database, provider, and multi-region topology variables from active context
DATABASE_DBaaS_INSTALLATION_TYPE="$("${get_variable_value_script}" DATABASE_DBaaS_INSTALLATION_TYPE)"
CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
DATABASE_INSTALLATION_TYPE="$("${get_variable_value_script}" DATABASE_INSTALLATION_TYPE)"
DB_PORT="$("${get_variable_value_script}" DB_PORT)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
BUILD_FROM_SNAPSHOT="$("${get_variable_value_script}" BUILD_FROM_SNAPSHOT)"
MULTI_REGION="$("${get_variable_value_script}" MULTI_REGION)"
PRIMARY_REGION="$("${get_variable_value_script}" PRIMARY_REGION)"
DBaaS_PUBLIC_ENDPOINT="$("${get_variable_value_script}" DBaaS_PUBLIC_ENDPOINT)"
DEPLOYMENT_MODE="$("${get_variable_value_script}" DEPLOYMENT_MODE)"
WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"
VPC_IP_RANGE="$("${get_variable_value_script}" VPC_IP_RANGE)"

# Verify that the core software configuration file exists and is readable
software_file="${BUILD_HOME}/configuration/software.dat"
if [ ! -f "${software_file}" ] || [ ! -r "${software_file}" ]
then
	status "Error: Cannot read software configuration file at ${software_file}"
	exit 1
fi

# Extract the active orchestration tool (cli or api) from software.dat
orchestration_tool="$(${AWK} -F':' '/^ORCHESTRATION_TOOL:/ {print $NF}' "${software_file}")"

# Prevent managed DBaaS provisioning when running in DEVELOPMENT mode
if [ "${DEPLOYMENT_MODE}" = "DEVELOPMENT" ] && [ "${DATABASE_INSTALLATION_TYPE}" = "DBaaS" ]
then
	status "You are attempting to provision a managed database in development mode, this isn't supported you need to redeploy in production mode"
	exit 1
fi

verify_selected_engine_script="${BUILD_HOME}/services/database/dbaas/${CLOUDHOST}/${orchestration_tool}/verify_selected_engine.sh"
obtain_dbaas_id_script="${BUILD_HOME}/services/database/dbaas/${CLOUDHOST}/${orchestration_tool}/obtain_dbaas_id.sh"
create_dbaas_server_script="${BUILD_HOME}/services/database/dbaas/${CLOUDHOST}/${orchestration_tool}/create_dbaas_server.sh"
check_dbaas_service_status_script="${BUILD_HOME}/services/database/dbaas/${CLOUDHOST}/${orchestration_tool}/check_dbaas_service_status.sh"
update_dbaas_firewall_script="${BUILD_HOME}/services/database/dbaas/${CLOUDHOST}/${orchestration_tool}/update_dbaas_firewall.sh"
obtain_dbaas_details_script="${BUILD_HOME}/services/database/dbaas/${CLOUDHOST}/${orchestration_tool}/obtain_dbaas_details.sh"
obtain_dbaas_cert_script="${BUILD_HOME}/services/database/dbaas/${CLOUDHOST}/${orchestration_tool}/obtain_dbaas_cert.sh"

# Format for GUI-provisioned / 3rd-party External DBaaS:
# DATABASE_DBaaS_INSTALLATION_TYPE="<MySQL|Postgres>:EXTERNAL:<host>:<port>:<db_name>:<db_username>:<db_password>"
db_mode="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $2}')"

if [ "${db_mode}" = "EXTERNAL" ]
then
	DB_IDENTIFIER="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $3}')"
	DB_PORT="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $4}')"
	DB_NAME="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $5}')"
#	DB_USERNAME="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $6}')"
#	DB_PASSWORD="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $7}')"
else
	# Orchestrate cloud-managed DBaaS creation or reuse on single-region / primary builds
	if [ "${DATABASE_INSTALLATION_TYPE}" = "DBaaS" ] && { [ "${MULTI_REGION}" = "0" ] || { [ "${MULTI_REGION}" = "1" ] && [ "${PRIMARY_REGION}" = "1" ]; }; }
	then
		if [ ! -n "${VPC_IP_RANGE}" ]
		then
			status "Error: VPC_IP_RANGE is not set"
			exit 1
		fi

		# Verify that the requested DBaaS engine and version are supported by the provider
		set +e
		"${verify_selected_engine_script}"
		exit_code="$?"
		set -e

		if [ "${exit_code}" -ne 0 ]
		then
			status "Database Engine not successfully verified"
			exit 1
		fi

		# Check if a matching managed database cluster already exists
		set +e
		database_id="$("${obtain_dbaas_id_script}")"
		exit_code="$?"
		set -e

		if [ "${exit_code}" -ne 0 ]
		then
			# Provision a new managed DBaaS cluster and wait for it to become active
			"${create_dbaas_server_script}"

			set +e
			"${check_dbaas_service_status_script}"
			exit_code="$?"
			set -e

			if [ "${exit_code}" -ne 0 ]
			then
				status "Could not verify DBaaS Server status"
				exit 1
			fi
		else
			# Reuse the existing active DBaaS cluster and temporarily open access for build setup
			status "A database with id ${database_id} is already active, not provisioning a new one"

			set +e
			"${update_dbaas_firewall_script}" "${database_id}" "${VPC_IP_RANGE}"
			exit_code="$?"
			set -e

			if [ "${exit_code}" -ne 0 ]
			then
				status "failed to update firewall allowed ip list"
				exit 1
			fi
		fi

		# Re-fetch the verified cluster ID and extract connection credentials and SSL certificate
		set +e
		database_id="$("${obtain_dbaas_id_script}")"
		exit_code="$?"
		set -e

		if [ "${exit_code}" -eq 0 ] && [ -n "${database_id}" ]
		then
			set +e
			db_payload="$("${obtain_dbaas_details_script}" "${database_id}")"
			exit_code="$?"
			set -e

			if [ "${exit_code}" -eq 0 ] && [ -n "${db_payload}" ]
			then
				eval "${db_payload}"
			else
				status "Error: Failed to retrieve database details."
				exit 1
			fi

			set +e
			"${obtain_dbaas_cert_script}" "${database_id}"
			exit_code="$?"
			set -e

			if [ "${exit_code}" -eq 0 ]
			then
				status "Database considered to be in a running state"
			fi

			status ""
			status "The rest of the settings for your database are as follows:"
			status "##########################################################"
			status "USERNAME:${DB_USERNAME}"
			status "PASSWORD:${DB_PASSWORD}"
			status "HOST:${DB_IDENTIFIER}"
			status "PORT:${DB_PORT}"
			status "DB NAME:${DB_NAME}"
			status "##########################################################"
		else
			status "Could not obtain database id"
			exit 1
		fi

	#else
		# Self-managed database strategy: generate randomized alphanumeric credentials via OpenSSL
#		DB_NAME="n$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-8 | "${TR}" '[:upper:]' '[:lower:]')n"
#		DB_PASSWORD="p$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-8 | "${TR}" '[:upper:]' '[:lower:]')p"
#		DB_USERNAME="u$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-8 | "${TR}" '[:upper:]' '[:lower:]')u"
#		DB_IDENTIFIER="self-managed"
	fi
fi

# On secondary multi-region builds, pull shared database credentials from the distributed datastore
if [ "${MULTI_REGION}" = "1" ] && [ "${PRIMARY_REGION}" = "0" ]
then
	"${mount_datastore_script}" "multi-region" "distributed"

	datastore_list="$("${list_from_datastore_script}" "multi-region" "credentials.dat")"
	if [ -n "${datastore_list}" ]
	then
		"${get_from_datastore_script}" "multi-region" "credentials.dat" "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}"

		credential_target="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials.dat"
		DB_NAME="$(${GREP} DB_NAME "${credential_target}" | ${AWK} -F'=' '{print $NF}')"
		DB_PASSWORD="$(${GREP} DB_PASSWORD "${credential_target}" | ${AWK} -F'=' '{print $NF}')"
		DB_USERNAME="$(${GREP} DB_USERNAME "${credential_target}" | ${AWK} -F'=' '{print $NF}')"
		DB_PORT="$(${GREP} DB_PORT "${credential_target}" | ${AWK} -F'=' '{print $NF}')"
		DB_IDENTIFIER="${DBaaS_PUBLIC_ENDPOINT}"
	else
		status "Credentials not found when making a multi region deployment to a non primary region"
		exit 1
	fi
fi

# Restore saved database credentials when rebuilding from a whole-machine snapshot
snapshot_base="${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots"
if [ "${BUILD_FROM_SNAPSHOT}" = "1" ] && [ -f "${snapshot_base}/db_credentials.dat" ]
then
	DB_USERNAME="$(${GREP} USERNAME "${snapshot_base}/db_credentials.dat" | ${AWK} -F':' '{print $NF}')"
	DB_PASSWORD="$(${GREP} PASSWORD "${snapshot_base}/db_credentials.dat" | ${AWK} -F':' '{print $NF}')"
	DB_NAME="$(${GREP} DBNAME "${snapshot_base}/db_credentials.dat" | ${AWK} -F':' '{print $NF}')"

	if [ ! -d "${snapshot_base}" ]
	then
		"${MKDIR}" -p "${snapshot_base}"
	fi

	"${ECHO}" "USERNAME:${DB_USERNAME}" > "${snapshot_base}/db_credentials.dat.candidate"
	"${ECHO}" "PASSWORD:${DB_PASSWORD}" >> "${snapshot_base}/db_credentials.dat.candidate"
	"${ECHO}" "DBNAME:${DB_NAME}" >> "${snapshot_base}/db_credentials.dat.candidate"
fi

#####################################################
#This shouldn't be needed any more should be able to use the "EXTERNAL" DBaaS method on secondary domains at deployment time
#and pass in the credentials there rather than using the multi-region datastore.
#be aware that I need to test that if the primary region is rebuilt it can be brought back online if I know the credentials
#and url for the database along with setting it to be EXTERNAL (assuming that the database isn't taken offline itself)
#and treating the primary region DB setup as if it was a secondary region or external
########################################################

# On primary multi-region builds, publish database credentials to the distributed datastore
#if [ "${MULTI_REGION}" = "1" ] && [ "${PRIMARY_REGION}" = "1" ]
#then
#	primary_cred_dir="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}"
#	if [ ! -d ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER} ]
#	then
#		"${MKDIR}" -p ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}
#	fi
#	"${ECHO}" "DB_NAME=${DB_NAME}" > "${primary_cred_dir}/credentials.dat"
#	"${ECHO}" "DB_PASSWORD=${DB_PASSWORD}" >> "${primary_cred_dir}/credentials.dat"
#	"${ECHO}" "DB_USERNAME=${DB_USERNAME}" >> "${primary_cred_dir}/credentials.dat"
#	"${ECHO}" "DB_PORT=${DB_PORT}" >> "${primary_cred_dir}/credentials.dat"
#
#	"${mount_datastore_script}" "multi-region" "distributed"
#
#	datastore_check="$("${list_from_datastore_script}" "multi-region" "credentials.dat")"
#	if [ -n "${datastore_check}" ]
#	then
#		"${delete_from_datastore_script}" "multi-region" "credentials.dat" "distributed"
#	fi
#
#	"${put_to_datastore_script}" "multi-region" "${primary_cred_dir}/credentials.dat" "root" "distributed" "no"
#fi

# Persist final resolved database parameters into the global toolkit configuration
"${set_variable_value_script}" "DB_PASSWORD_super=${DB_PASSWORD}"
"${set_variable_value_script}" "DB_USERNAME_super=${DB_USERNAME}"
"${set_variable_value_script}" "DB_PORT=${DB_PORT}"
"${set_variable_value_script}" "DB_IDENTIFIER=${DB_IDENTIFIER}"
"${set_variable_value_script}" "DB_NAME=${DB_NAME}"

# generate randomized alphanumeric credentials for the least privileged user via OpenSSL
DB_PASSWORD="p$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-8 | "${TR}" '[:upper:]' '[:lower:]')p"
DB_USERNAME="u$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-8 | "${TR}" '[:upper:]' '[:lower:]')u"

"${set_variable_value_script}" "DB_PASSWORD=${DB_PASSWORD}"
"${set_variable_value_script}" "DB_USERNAME=${DB_USERNAME}"

exit 0
