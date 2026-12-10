#!/bin/sh
#: Name:        create_dbaas_server.sh
#: Purpose:     Provisions a managed Linode DBaaS cluster (MySQL or PostgreSQL) within a VPC via API.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       create_dbaas_server.sh
#:              create_dbaas_server.sh [-h|--help]
#:              Parameters:
#:              None       Reads DATABASE_DBaaS_INSTALLATION_TYPE, MULTI_REGION, PRIMARY_REGION, and TOKEN.
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - External binaries: cat, echo, grep, cut, awk, curl, jq
#:              Exit Codes:
#:              0          Target database server provision request transmitted safely
#:              1          Missing context paths, network faults, or provider API error response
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

# Parse colon-delimited cluster attributes from DATABASE_DBaaS_INSTALLATION_TYPE
# Format: MySQL:DBAAS:<engine>:<region>:<machine_type>:<cluster_size>:<cluster_label>:<db_name>::<vpc_id>:<subnet_id>
# or for Postgres
# Format: Postgres:DBAAS:<engine>:<region>:<machine_type>:<cluster_size>:<cluster_label>:<db_name>:<vpc_id>:<subnet_id>
engine="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $3}')"
db_region="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $4}')"
machine_type="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $5}')"
cluster_size="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $6}')"
label="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $7}')"
vpc_id="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $9}')"
subnet_id="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $10}')"

if [ -z "${engine}" ] || [ -z "${db_region}" ] || [ -z "${machine_type}" ] || [ -z "${label}" ]
then
	status "Error: Missing required cluster attributes in DATABASE_DBaaS_INSTALLATION_TYPE."
	exit 1
fi

# Enable public VPC access only when acting as the primary hub in a multi-region topology
if [ "${MULTI_REGION}" = "1" ] && [ "${PRIMARY_REGION}" = "1" ]
then
	public_access="true"
else
	public_access="false"
fi

# Build the JSON provisioning request body safely via jq (validates integer/boolean types)
json_payload="$(${JQ} -n \
--arg lbl "${label}" \
--arg reg "${db_region}" \
--arg typ "${machine_type}" \
--arg eng "${engine}" \
--argjson size "${cluster_size:-null}" \
--argjson vpc "${vpc_id:-null}" \
--argjson sub "${subnet_id:-null}" \
--argjson pub "${public_access}" \
'{
label: $lbl,
region: $reg,
type: $typ,
engine: $eng,
cluster_size: $size,
ssl_connection: true,
allow_list: ["0.0.0.0/0"],
private_network: {
vpc_id: $vpc,
subnet_id: $sub,
public_access: $pub
}
}' 2>/dev/null)"

if [ -z "${json_payload}" ] || [ -z "${cluster_size}" ] || [ -z "${vpc_id}" ] || [ -z "${subnet_id}" ]
then
	status "Error: Failed to generate a valid JSON provisioning payload (check numeric fields: cluster_size, vpc_id, subnet_id)."
	exit 1
fi

# Assemble endpoint from split components to prevent browser URL rewriting during copy-paste
api_sub="api"
api_domain="linode.com"
api_path="v4/databases/${db_type}/instances"
endpoint="https://${api_sub}.${api_domain}/${api_path}"

# Submit the DBaaS creation POST request with token passed securely via stdin
set +e
api_response="$(${ECHO} "Authorization: Bearer ${TOKEN}" | ${CURL} -H @- -s --connect-timeout 15 --max-time 30 -X POST "${endpoint}" -H "Content-Type: application/json" -d "${json_payload}")"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ] || [ -z "${api_response}" ]
then
	status "Failed to provision ${db_family} DBaaS server (Network/Curl infrastructure execution error)."
	exit 1
fi

# Inspect the returned JSON payload for Linode API error objects
if "${ECHO}" "${api_response}" | "${JQ}" -e '.errors' >/dev/null 2>&1
then
	api_err_msg="$(${ECHO} "${api_response}" | ${JQ} -r '.errors[0].reason // .errors.reason // "Unknown API error pattern structure."')"
	status "Failed to provision ${db_family} DBaaS server. Cloud Provider Reason: ${api_err_msg}"
	exit 1
fi

status "Database provision request (${db_family}) successfully submitted for instance '${label}'."
exit 0
