#!/bin/sh
#: Name:        GetServerPublicIPAddresses.sh
#: Purpose:     Retrieves all IPv4 addresses for Linode servers matching a specified type.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       GetServerPublicIPAddresses.sh <server_type>
#:              GetServerPublicIPAddresses.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] The server type/name substring to match within instance labels.
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - ${BUILD_HOME}/configuration/software.dat
#:              - ${BUILD_HOME}/services/server/linode/<orchestration_tool>/list_instances.sh
#:              - External binaries: cat, echo, grep, cut, awk, tr, jq
#:              Exit Codes:
#:              0          One or more IP addresses were found and printed to stdout
#:              1          Missing arguments, invalid config, network failure, or no matching servers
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

# Read software.dat and resolve the active orchestration tool (cli or api)
software_file="${BUILD_HOME}/configuration/software.dat"
if [ ! -f "${software_file}" ] || [ ! -r "${software_file}" ]
then
	status "Error: Cannot read software configuration file at ${software_file}"
	exit 1
fi

orchestration_tool="$(${AWK} -F':' '/^ORCHESTRATION_TOOL:/ {print $NF}' "${software_file}" 2>/dev/null | "${TR}" -d ' ')"

if [ -z "${orchestration_tool}" ]
then
	status "Error: ORCHESTRATION_TOOL not found in ${software_file}"
	exit 1
fi

if [ ! -d "${BUILD_HOME}/services/server/linode/${orchestration_tool}" ]
then
	orchestration_tool="api"
fi

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
list_instances_script="${BUILD_HOME}/services/server/linode/${orchestration_tool}/list_instances.sh"

# Route status log entries to the centralized logging utility
status()
{
	"${log_status_messages_script}" "${1}"
}

# Validate that the required server type argument was provided
if [ -z "${1}" ]
then
	status "Error: Server type argument is required."
	status "Usage: $0 <server_type>"
	exit 1
fi

server_type="${1}"

# Retrieve authentication token and target region from active deployment context
TOKEN="$("${get_variable_value_script}" TOKEN)"
REGION="$("${get_variable_value_script}" REGION)"


# Query active Linode instances in the target region via the orchestration wrapper
set +e
response="$("${list_instances_script}" "${REGION}")"
curl_status="$?"
set -e

# Filter the instance catalog (supporting both API .data[] and CLI .[] shapes) by label substring
if [ "${curl_status}" -eq 0 ] && [ -n "${response}" ]
then
	output="$(${ECHO} "${response}" | ${JQ} -r --arg search "${server_type}" '(if type == "object" and has("data") then .data else . end)[] | select(.label | contains($search)).ipv4[] // empty')"

	if [ -z "${output}" ]
	then
		status "Error: No matching server instance found for server type ${server_type}."
		exit 1
	else
		"${ECHO}" "${output}"
	fi
else
	status "Network request failed. Check your API token or URL."
	exit 1
fi

exit 0
