#!/bin/sh
#: Name:        obtain_dbaas_details.sh
#: Purpose:     Extracts connection details and credentials for a Linode DBaaS instance (MySQL or PostgreSQL).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       obtain_dbaas_details.sh <database_id>
#:              obtain_dbaas_details.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] The unique Linode platform identifier ID of the active database instance.
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - External binaries: cat, echo, grep, cut, awk, curl, jq, sed
#:              Exit Codes:
#:              0          Runtime database engine parameter variables resolved and emitted cleanly
#:              1          Missing context parameters or target property extraction faults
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

# Route status log entries to the centralized logging utility
status()
{
	"${log_status_messages_script}" "${1}"
}

# Validate that the required target database instance ID argument was provided
if [ -z "${1}" ]
then
	status "Error: Database ID parameter is required."
	status "Usage: $0 <database_id>"
	exit 1
fi

database_id="${1}"

# Retrieve DBaaS specification string, multi-region flags, and API token from active context
DATABASE_DBaaS_INSTALLATION_TYPE="$("${get_variable_value_script}" DATABASE_DBaaS_INSTALLATION_TYPE)"
MULTI_REGION="$("${get_variable_value_script}" MULTI_REGION)"
PRIMARY_REGION="$("${get_variable_value_script}" PRIMARY_REGION)"
TOKEN="$("${get_variable_value_script}" TOKEN)"

if [ -z "${DATABASE_DBaaS_INSTALLATION_TYPE}" ] || [ -z "${TOKEN}" ]
then
	status "Error: Failed to fetch required context variables (DATABASE_DBaaS_INSTALLATION_TYPE or TOKEN)."
	exit 1
fi

# Resolve Linode API database family slug ('mysql' or 'postgresql') from Field 1
db_family="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $1}')"
case "${db_family}" in
	MySQL|mysql)
		db_type="mysql"
		;;
	Postgres|PostgreSQL|postgres|postgresql)
		db_type="postgresql"
		;;
	*)
		status "Error: Unsupported database family '${db_family}' in DATABASE_DBaaS_INSTALLATION_TYPE."
		exit 1
		;;
esac

# Extract application-level database name, username, and password from the configuration string
db_name="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $8}')"
db_username="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $9}')"
db_password="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $10}')"

# Switch endpoint host prefix to 'public-' when operating as the primary hub in multi-region mode
if [ "${MULTI_REGION}" = "1" ] && [ "${PRIMARY_REGION}" = "1" ]
then
	db_scope_prefix="public-"
else
	db_scope_prefix=""
fi

# Assemble endpoints from split components to prevent browser URL rewriting during copy-paste
api_sub="api"
api_domain="linode.com"
instance_path="v4/databases/${db_type}/instances/${database_id}"
creds_path="v4/databases/${db_type}/instances/${database_id}/credentials"
instance_endpoint="https://${api_sub}.${api_domain}/${instance_path}"
creds_endpoint="https://${api_sub}.${api_domain}/${creds_path}"

# Query instance metadata with token passed securely via stdin
set +e
api_instance_json="$(${ECHO} "Authorization: Bearer ${TOKEN}" | ${CURL} -H @- -s --connect-timeout 15 --max-time 30 -X GET "${instance_endpoint}")"
instance_exit_code="$?"
set -e

if [ "${instance_exit_code}" -ne 0 ] || [ -z "${api_instance_json}" ]
then
	status "Failed to retrieve metadata for database ${database_id} (Network/Curl infrastructure execution error)."
	exit 1
fi

if "${ECHO}" "${api_instance_json}" | "${JQ}" -e '.errors' >/dev/null 2>&1
then
	api_err_msg="$(${ECHO} "${api_instance_json}" | ${JQ} -r '.errors[0].reason // .errors.reason // "Unknown API error parameters."')"
	status "Failed to retrieve metadata for database ${database_id}. Cloud Provider Reason: ${api_err_msg}"
	exit 1
fi

# Query root credentials with token passed securely via stdin
set +e
api_credentials_json="$(${ECHO} "Authorization: Bearer ${TOKEN}" | ${CURL} -H @- -s --connect-timeout 15 --max-time 30 -X GET "${creds_endpoint}")"
creds_exit_code="$?"
set -e

if [ "${creds_exit_code}" -ne 0 ] || [ -z "${api_credentials_json}" ]
then
	status "Failed to retrieve credentials for database ${database_id} (Network/Curl infrastructure execution error)."
	exit 1
fi

if "${ECHO}" "${api_credentials_json}" | "${JQ}" -e '.errors' >/dev/null 2>&1
then
	api_err_msg="$(${ECHO} "${api_credentials_json}" | ${JQ} -r '.errors[0].reason // .errors.reason // "Unknown API error parameters."')"
	status "Failed to retrieve credentials for database ${database_id}. Cloud Provider Reason: ${api_err_msg}"
	exit 1
fi

# Parse cluster attributes and root credentials from the returned JSON payloads
CLUSTER_NAME="$(${ECHO} "${api_instance_json}" | ${JQ} -r '.label // empty')"
DB_IDENTIFIER="$(${ECHO} "${api_instance_json}" | ${JQ} -r '.hosts.primary // empty')"
DB_USERNAME="$(${ECHO} "${api_credentials_json}" | ${JQ} -r '.username // empty')"
DB_PASSWORD="$(${ECHO} "${api_credentials_json}" | ${JQ} -r '.password // empty')"
DB_PORT="$(${ECHO} "${api_instance_json}" | ${JQ} -r '.port // empty')"
DB_NAME="${db_name}"

# Verify that every required connection attribute resolved to a non-empty value
for var_name in CLUSTER_NAME DB_IDENTIFIER DB_USERNAME DB_PASSWORD DB_PORT DB_NAME db_username db_password
do
	eval "var_val=\${$var_name}"
	if [ -z "${var_val}" ]
	then
		status "Error: Required variable '${var_name}' is not set, empty, or failed API lookup constraints."
		exit 1
	fi
done

# Rewrite the primary endpoint hostname prefix when cross-region public routing is active
if [ -n "${db_scope_prefix}" ]
then
	DB_IDENTIFIER="$(${ECHO} "${DB_IDENTIFIER}" | ${SED} "s/^private-/${db_scope_prefix}/")"
fi

# Combine admin credentials with application-level credentials using the ':::' delimiter
#DB_USERNAME="${DB_USERNAME}:::${db_username}"
#DB_PASSWORD="${DB_PASSWORD}:::${db_password}"

# Emit shell-eval-compatible variable assignments to stdout for parent orchestrators
"${CAT}" <<EOF
CLUSTER_NAME='${CLUSTER_NAME}'
DB_IDENTIFIER='${DB_IDENTIFIER}'
DB_USERNAME='${DB_USERNAME}'
DB_PASSWORD='${DB_PASSWORD}'
DB_PORT='${DB_PORT}'
DB_NAME='${DB_NAME}'
EOF

exit 0
