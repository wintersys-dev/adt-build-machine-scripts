#!/bin/sh
#: Name:        get_vpc_ips.sh
#: Purpose:     Lists all allocated IP addresses across VPC configurations in a region via API.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       get_vpc_ips.sh <region>
#:              get_vpc_ips.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] The targeted geographic region identifier (e.g., eu-west, us-east).
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - External binaries: cat, echo, grep, cut, sed, curl, jq
#:              Exit Codes:
#:              0          Regional VPC IP array queried and printed cleanly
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

# Validate that the required geographic region argument was provided
if [ -z "${1}" ]
then
	status "Error: Region argument is required."
	status "Usage: $0 <region>"
	exit 1
fi

region="${1}"

# Retrieve the cloud provider authentication token from the active deployment context
TOKEN="$("${get_variable_value_script}" TOKEN)"

if [ -z "${TOKEN}" ]
then
	status "Error: Failed to fetch required context variables (TOKEN)."
	exit 1
fi

# Construct the X-Filter JSON header safely via jq to avoid quote injection
x_filter_header="$(${JQ} -n -c --arg reg "${region}" '{"region": $reg}' 2>/dev/null)"

if [ -z "${x_filter_header}" ]
then
	status "Error: Failed to safely construct X-Filter JSON header configuration."
	exit 1
fi

# Assemble endpoint from split components to prevent browser URL rewriting during copy-paste
api_sub="api"
api_domain="linode.com"
api_path="v4/vpcs/ips"
endpoint="https://${api_sub}.${api_domain}/${api_path}"

# Submit the regional VPC IP lookup GET request with token passed securely via stdin
set +e
RESPONSE=$("${ECHO}" "Authorization: Bearer ${TOKEN}" | "${CURL}" -H @- -s -H "X-Filter: ${x_filter_header}" "${endpoint}" -w "\nHTTP_STATUS:%{http_code}")
set -e

# Separate the HTTP status code and JSON response body
HTTP_CODE=$("${ECHO}" "${RESPONSE}" | "${GREP}" "HTTP_STATUS:" | "${CUT}" -d':' -f2)
RESPONSE_BODY=$("${ECHO}" "${RESPONSE}" | "${SED}" '/HTTP_STATUS:/d')

# Evaluate HTTP status code and output the extracted .data array on success
case "${HTTP_CODE}" in
	200)
		"${ECHO}" "${RESPONSE_BODY}" | "${JQ}" '.data'
		exit 0
		;;
	400)
		status "Error 400: Bad Request. Check syntax or target endpoint schema."
		status "API Detail: ${RESPONSE_BODY}"
		exit 1
		;;
	401)
		status "Error 401: Unauthorized. Your authentication TOKEN is invalid or has expired."
		exit 1
		;;
	403)
		status "Error 403: Forbidden. Token lacks permissions to look up VPC layouts."
		exit 1
		;;
	404)
		status "Error 404: Not Found. The endpoint or requested region layout could not be found."
		status "API Detail: ${RESPONSE_BODY}"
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
