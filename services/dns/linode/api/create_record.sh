#!/bin/sh
#: Name:        create_record.sh
#: Purpose:     Creates a new DNS zone or DNS record on Linode via REST API.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       create_record.sh <domain_id_or_zone> <json_payload>
#:              create_record.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Numerical identifier of the target DNS domain (or "zone" for new zone).
#:              $2         [Required] The JSON payload defining the DNS zone or record attributes.
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - External binaries: cat, echo, grep, cut, sed, curl, jq
#:              Exit Codes:
#:              0          DNS zone or record created cleanly
#:              *          Missing arguments, layout faults, or non-2xx HTTP status code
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
	echo "Application root configuration file missing at /home/buildhome.dat" >&2
	exit 1
fi

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

# Route status log entries strictly to stderr so stdout remains clean JSON for callers
status()
{
	"${log_status_messages_script}" "${1}" 2>/dev/null >&2
}

# Validate that the required JSON payload argument was provided
if [ -z "${1}" ] || [ -z "${2}" ]
then
	status "Error: JSON payload argument is required."
	status "Usage: $0 <domain_id_or_zone> <json_payload>"
	exit 1
fi

domain_id="${1}"
json_payload="${2}"

# Assemble endpoint from split components to prevent browser URL rewriting during copy-paste
api_sub="api"
api_domain="linode.com"
api_path="v4/domains"

if [ "${domain_id}" = "zone" ]
then
	endpoint="https://${api_sub}.${api_domain}/${api_path}"
else
	endpoint="https://${api_sub}.${api_domain}/${api_path}/${domain_id}/records"
fi

# Retrieve the cloud provider authentication token from the active deployment context
TOKEN="$("${get_variable_value_script}" TOKEN)"

if [ -z "${TOKEN}" ]
then
	status "Error: Failed to fetch required context variables (TOKEN)."
	exit 1
fi

# Submit the DNS zone or record creation POST request with token passed securely via stdin
set +e
RESPONSE="$(${ECHO} "Authorization: Bearer ${TOKEN}" | ${CURL} -H @- -s --connect-timeout 15 --max-time 30 -X POST -H "Content-Type: application/json" -d "${json_payload}" "${endpoint}" -w "\nHTTP_STATUS:%{http_code}")"
set -e

# Separate the HTTP status code and JSON response body
HTTP_CODE=$("${ECHO}" "${RESPONSE}" | "${GREP}" "HTTP_STATUS:" | "${CUT}" -d':' -f2)
RESPONSE_BODY=$("${ECHO}" "${RESPONSE}" | "${SED}" '/HTTP_STATUS:/d')

# Evaluate HTTP status code and emit response JSON on success
case "${HTTP_CODE}" in
	200|201)
		"${ECHO}" "${RESPONSE_BODY}" | "${JQ}" '.data // .'
		exit 0
		;;
	400)
		status "Error 400: Bad Request. Check JSON payload syntax or schema."
		status "API Detail: ${RESPONSE_BODY}"
		exit 1
		;;
	401)
		status "Error 401: Unauthorized. Your authentication TOKEN is invalid or has expired."
		exit 1
		;;
	403)
		status "Error 403: Forbidden. Token lacks permissions for this DNS operation."
		exit 1
		;;
	404)
		status "Error 404: Not Found. Target Linode domain does not exist."
		exit 1
		;;
	429)
		status "Error 429: Rate Limit Exceeded. Back off request frequency."
		exit 1
		;;
	5*)
		status "Error ${HTTP_CODE}: Linode Gateway or Remote Server Exception."
		exit 1
		;;
	*)
		status "Error ${HTTP_CODE}: Remote endpoint refused connection or threw an unexpected code."
		status "API Detail: ${RESPONSE_BODY}"
		exit 1
		;;
esac

exit 0
