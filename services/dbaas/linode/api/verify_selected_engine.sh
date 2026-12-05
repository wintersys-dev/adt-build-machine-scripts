#!/bin/sh
#: Name:        verify_selected_engine.sh
#: Purpose:     Validates chosen database engine compatibility against Linode's DBaaS catalog.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       verify_selected_engine.sh
#:              verify_selected_engine.sh [-h|--help]
#:              Parameters:
#:              None       Reads DATABASE_DBaaS_INSTALLATION_TYPE and TOKEN via GetVariableValue.sh.
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - External binaries: cat, echo, grep, cut, awk, curl, jq
#:              Exit Codes:
#:              0          Target database engine successfully verified against cloud catalog
#:              1          Missing configuration contexts, API errors, or unsupported engine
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

# Extract the target engine identifier string from the 3rd colon-delimited field
engine="$(${ECHO} "${DATABASE_DBaaS_INSTALLATION_TYPE}" | ${AWK} -F':' '{print $3}')"

if [ -z "${engine}" ]
then
	status "Error: Missing database engine identifier in DATABASE_DBaaS_INSTALLATION_TYPE."
	exit 1
fi

# Assemble endpoint from split components to prevent browser URL rewriting during copy-paste
api_sub="api"
api_domain="linode.com"
api_path="v4/databases/engines"
endpoint="https://${api_sub}.${api_domain}/${api_path}"

# Query available managed database engines with token passed securely via stdin
set +e
api_response="$(${ECHO} "Authorization: Bearer ${TOKEN}" | ${CURL} -H @- -s --connect-timeout 15 --max-time 30 "${endpoint}")"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ] || [ -z "${api_response}" ]
then
	status "Failed to obtain list of available engines (Network/Curl infrastructure execution error)."
	exit 1
fi

# Inspect the returned JSON payload for Linode API error objects
if "${ECHO}" "${api_response}" | "${JQ}" -e '.errors' >/dev/null 2>&1
then
	api_err_msg="$(${ECHO} "${api_response}" | ${JQ} -r '.errors[0].reason // .errors.reason // "Unknown API error parameters."')"
	status "Failed to obtain engine list. Cloud Provider Reason: ${api_err_msg}"
	exit 1
fi

# Extract all supported engine IDs from the returned catalog payload
available_engines="$(${ECHO} "${api_response}" | ${JQ} -r '.data[].id // empty')"

if [ -z "${available_engines}" ]
then
	status "Failed to parse available engines from the cloud management catalog metadata."
	exit 1
fi

# Verify that the configured engine exists as an exact fixed-string word match in the available list
set +e
"${ECHO}" "${available_engines}" | "${GREP}" -F -q -w "${engine}"
match_code="$?"
set -e

if [ "${match_code}" -ne 0 ]
then
	status "The database engine you have selected (${engine}) is not available. Please correct and re-deploy."
	exit 1
fi

status "Database engine '${engine}' successfully verified against cloud catalog... OK to proceed."
exit 0
