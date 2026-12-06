#!/bin/sh
#: Name:        create_dbaas_server.sh
#: Purpose:     Provisions a managed Linode DBaaS server within a VPC via linode-cli.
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
#:              - External binaries: cat, echo, grep, cut, awk, linode-cli
#:              Exit Codes:
#:              0          Target database server provision request transmitted safely via CLI
#:              1          Missing context paths, missing CLI binary, or execution failure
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

# Parse colon-delimited cluster attributes from DATABASE_DBaaS_INSTALLATION_TYPE
# Format: MySQL:DBAAS:<engine>:<region>:<machine_type>:<cluster_size>:<cluster_label>:<db_name>:<db_username>:<db_password>:<vpc_id>:<subnet_id>
# or for Postgres
# Format: Postgres:DBAAS:<engine>:<region>:<machine_type>:<cluster_size>:<cluster_label>:<db_name>:<db_username>:<db_password>:<vpc_id>:<subnet_id>
engine="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $3}')"
db_region="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $4}')"
machine_type="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $5}')"
cluster_size="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $6}')"
label="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $7}')"
vpc_id="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $11}')"
subnet_id="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $12}')"

# Validate all required cluster attributes before executing CLI creation
if [ -z "${engine}" ] || [ -z "${db_region}" ] || [ -z "${machine_type}" ] || [ -z "${cluster_size}" ] || [ -z "${label}" ] || [ -z "${vpc_id}" ] || [ -z "${subnet_id}" ]
then
	status "Error: Missing required cluster attributes in DATABASE_DBaaS_INSTALLATION_TYPE."
	exit 1
fi

# Enable public VPC access only when acting as the primary hub in a multi-region topology
public_access_flag="--private_network.public_access"
if [ "${MULTI_REGION}" = "1" ] && [ "${PRIMARY_REGION}" = "1" ]
then
	public_access_val="true"
else
	public_access_val="false"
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

# Verify that the linode-cli binary is installed and executable
if [ ! -x /usr/local/bin/linode-cli ]
then
	status "Error: Linode CLI binary missing or not executable at /usr/local/bin/linode-cli"
	exit 1
fi

# Export authentication token temporarily for linode-cli execution
export LINODE_CLI_TOKEN="${TOKEN}"

# Dispatch DBaaS creation via linode-cli with errexit paused to capture output and exit code
set +e
cli_output="$(/usr/local/bin/linode-cli databases ${db_type}-create --no-defaults \
--label "${label}" \
--region "${db_region}" \
--type "${machine_type}" \
--cluster_size "${cluster_size}" \
--engine "${engine}" \
--ssl_connection true \
--allow_list "0.0.0.0/0" \
--private_network.vpc_id "${vpc_id}" \
--private_network.subnet_id "${subnet_id}" \
"${public_access_flag}" "${public_access_val}" 2>&1)"
exit_code="$?"
set -e

# Clear the sensitive token variable immediately after the CLI call finishes
unset LINODE_CLI_TOKEN

if [ "${exit_code}" -ne 0 ]
then
	status "Failed to provision DBaaS server via Linode CLI. Reason: ${cli_output}"
	exit 1
fi

status "Database provision request successfully submitted via CLI for instance '${label}'."
exit 0
