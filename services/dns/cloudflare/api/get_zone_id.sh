#!/bin/sh
#: Name:        get_zone_id.sh
#: Purpose:     Resolves the unique Cloudflare zone identifier ID for a given root domain name.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       get_zone_id.sh <zone_name>
#:              get_zone_id.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] The apex root domain zone name (e.g. "example.com").
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - External binaries: cat, echo, tr, grep, cut, sed, awk, curl, jq
#:              Exit Codes:
#:              0          Target Cloudflare zone ID resolved and printed cleanly
#:              1          Missing arguments, layout faults, network failure, or zone not found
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

# Route status log entries strictly to stderr so stdout remains clean zone ID output for callers
status()
{
	"${log_status_messages_script}" "${1}" 2>/dev/null >&2
}

# Validate that the required zone_name argument was provided
if [ -z "${1}" ]
then
	status "Error: zone_name parameter is required."
	status "Usage: $0 <zone_name>"
	exit 1
fi

# Strip any accidental whitespace/newlines from zone_name to prevent curl URL syntax errors
zone_name="$(${ECHO} "${1}" | ${TR} -d '[:space:]')"

if [ -z "${zone_name}" ]
then
	status "Error: zone_name is empty after whitespace removal."
	exit 1
fi

# Retrieve Cloudflare authentication credentials from active deployment context
DNS_USERNAME="$("${get_variable_value_script}" DNS_USERNAME)"
DNS_SECURITY_KEY="$("${get_variable_value_script}" DNS_SECURITY_KEY)"
# Assemble endpoint from split components to prevent browser URL rewriting during copy-paste
api_sub="api"
api_domain="cloudflare.com"
api_path="client/v4/zones?name=${zone_name}"
endpoint="https://${api_sub}.${api_domain}/${api_path}"

# Submit the zone lookup GET request using Bearer token or legacy Global API Key
set +e
if "${ECHO}" "${DNS_SECURITY_KEY}" | "${GREP}" -q ':::'
then
	api_token="${DNS_SECURITY_KEY#*:::}"
	RESPONSE="$(${ECHO} "Authorization: Bearer ${api_token}" | ${CURL} -H @- -sS -w "\nHTTP_STATUS:%{http_code}" -X GET "${endpoint}" -H "Content-Type: application/json" 2>&1)"
else
	RESPONSE="$(${ECHO} "X-Auth-Key: ${DNS_SECURITY_KEY}" | ${CURL} -H @- -sS -w "\nHTTP_STATUS:%{http_code}" -X GET "${endpoint}" -H "X-Auth-Email: ${DNS_USERNAME}" -H "Content-Type: application/json" 2>&1)"
fi
CURL_EXIT="$?"
set -e

if [ "${CURL_EXIT}" -ne 0 ]
then
	status "Error: curl failed with exit code ${CURL_EXIT} while querying zone ID for ${zone_name}."
	status "Detail: ${RESPONSE}"
	exit 1
fi

# Separate the HTTP status code and JSON response body
HTTP_CODE="$(${ECHO} "${RESPONSE}" | ${GREP} '^HTTP_STATUS:' | "${CUT}" -d':' -f2)"
RESPONSE_BODY="$(${ECHO} "${RESPONSE}" | ${SED} '/^HTTP_STATUS:/d')"

# Evaluate HTTP status code and extract the matching zone ID on success
case "${HTTP_CODE}" in
	200|201)
		zone_id="$(${ECHO} "${RESPONSE_BODY}" | ${JQ} -r '.result[].id // empty')"
		if [ -z "${zone_id}" ]
		then
			status "No active zones found matching name '${zone_name}' in the DNS system."
			exit 1
		fi
		"${ECHO}" "${zone_id}"
		exit 0
		;;
	400)
		status "Error 400: Bad Request. Check zone_name (${zone_name}) parameter syntax."
		status "API Detail: ${RESPONSE_BODY}"
		exit 1
		;;
	401)
		status "Error 401: Unauthorized. Your Cloudflare API token or credentials are invalid."
		exit 1
		;;
	403)
		status "Error 403: Forbidden. Credentials lack permission to list zones."
		exit 1
		;;
	404)
		status "Error 404: Not Found. The requested Cloudflare API endpoint could not be found."
		status "API Detail: ${RESPONSE_BODY}"
		exit 1
		;;
	429)
		status "Error 429: Rate Limit Exceeded. Back off request frequency."
		exit 1
		;;
	5*)
		status "Error ${HTTP_CODE}: Cloudflare API or Upstream Server Exception."
		status "API Detail: ${RESPONSE_BODY}"
		exit 1
		;;
	*)
		status "Error ${HTTP_CODE:-UNKNOWN}: Unexpected response from Cloudflare API."
		status "API Detail: ${RESPONSE_BODY}"
		exit 1
		;;
esac
