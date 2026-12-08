#!/bin/sh
#: Name:        check_dbaas_service_status.sh
#: Purpose:     Monitors Linode MySQL DBaaS cluster status until active via linode-cli.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       check_dbaas_service_status.sh
#:              check_dbaas_service_status.sh [-h|--help]
#:              Parameters:
#:              None       Reads DATABASE_DBaaS_INSTALLATION_TYPE and TOKEN via GetVariableValue.sh.
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - External binaries: cat, echo, grep, cut, awk, linode-cli, jq, expr, sleep
#:              Exit Codes:
#:              0          Target database cluster verified in an active, running state
#:              1          Missing context paths, explicit platform failures, or polling timeout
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

# Retrieve DBaaS installation profile and authentication token from active context
DATABASE_DBaaS_INSTALLATION_TYPE="$("${get_variable_value_script}" DATABASE_DBaaS_INSTALLATION_TYPE)"
TOKEN="$("${get_variable_value_script}" TOKEN)"

if [ -z "${DATABASE_DBaaS_INSTALLATION_TYPE}" ] || [ -z "${TOKEN}" ]
then
	status "Error: Failed to fetch required context variables (DATABASE_DBaaS_INSTALLATION_TYPE or TOKEN)."
	exit 1
fi

# Extract the target database cluster label from the 7th colon-delimited field
label="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $7}')"

if [ -z "${label}" ]
then
	status "Error: Missing cluster label in DATABASE_DBaaS_INSTALLATION_TYPE."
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

# Verify that the linode-cli binary is installed and executable
if [ ! -x /usr/local/bin/linode-cli ]
then
	status "Error: Linode CLI binary missing or not executable at /usr/local/bin/linode-cli"
	exit 1
fi

# Export authentication token temporarily for linode-cli execution
export LINODE_CLI_TOKEN="${TOKEN}"

# Configure polling retry ceiling (50 attempts x 20s = 1000 seconds max wait)
max_attempts=50
sleep_interval=20
attempt=1

status "Waiting for database '${label}' to become active..."

# Poll Linode Managed Databases via CLI until the cluster reports 'active' or times out
while true
do
	# Query db instances via linode-cli; tolerate transient errors during provisioning
	set +e
	cli_output="$(/usr/local/bin/linode-cli --no-defaults databases ${db_type}-list --json 2>/dev/null)"
	set -e

	db_status=""
	if [ -n "${cli_output}" ]
	then
		db_status="$(${ECHO} "${cli_output}" | ${JQ} -r --arg lbl "${label}" '.[]? | select(.label == $lbl).status // empty' 2>/dev/null || true)"
	fi

	if [ -z "${db_status}" ]
	then
		status "Database '${label}' not found or API error. Retrying..."
	elif [ "${db_status}" = "active" ]
	then
		status "Database is ready and active!"
		unset LINODE_CLI_TOKEN
		break
	elif [ "${db_status}" = "failed" ] || [ "${db_status}" = "error" ]
	then
		status "Database deployment failed with status: ${db_status}"
		unset LINODE_CLI_TOKEN
		exit 1
	else
		status "Current status: '${db_status}' (Attempt ${attempt}/${max_attempts})..."
	fi

	# Abort cleanly if maximum polling attempts have been reached
	if [ "${attempt}" -ge "${max_attempts}" ]
	then
		total_wait_seconds="$(${EXPR} "${max_attempts}" \* "${sleep_interval}")"
		status "Timed out waiting for database to become active after ${total_wait_seconds} seconds."
		unset LINODE_CLI_TOKEN
		exit 1
	fi

	# Increment attempt counter and sleep before the next poll
	attempt="$(${EXPR} "${attempt}" + 1)"
	"${SLEEP}" "${sleep_interval}"
done

# Ensure the sensitive CLI token is cleared from the environment before exiting
unset LINODE_CLI_TOKEN
exit 0
