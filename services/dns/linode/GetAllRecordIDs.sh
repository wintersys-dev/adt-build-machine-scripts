#!/bin/sh
#: Name:        GetAllRecordIDs.sh
#: Purpose:     Resolves unique platform record identifiers for a targeted sub-domain node.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       GetAllRecordIDs.sh <fqdn>
#:              GetAllRecordIDs.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] The target Fully Qualified Domain Name (e.g. "://example.com").
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - ${BUILD_HOME}/configuration/software.dat
#:              - ${BUILD_HOME}/services/dns/linode/<orchestration_tool>/{get_domains,get_record_ids}.sh
#:              - External binaries: cat, echo, grep, cut, awk, jq
#:              Exit Codes:
#:              0          Target DNS record ID successfully resolved and printed
#:              1          Missing context paths, input parameter errors, or API/CLI failures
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

# Route status log entries to the centralized logging utility
status()
{
	"${log_status_messages_script}" "${1}"
}

# Validate that the required FQDN argument was provided
if [ -z "${1}" ]
then
	status "Error: Fully Qualified Domain Name parameter is required."
	status "Usage: $0 <fqdn>"
	exit 1
fi

# Split the FQDN into its base domain zone and leading sub-domain label
domain_url="$(${ECHO} "${1}" | ${CUT} -d'.' -f2-)"
sub_domain="$(${ECHO} "${1}" | ${AWK} -F'.' '{print $1}')"

# Read software.dat and resolve the active orchestration tool (cli or api)
software_file="${BUILD_HOME}/configuration/software.dat"
if [ ! -f "${software_file}" ] || [ ! -r "${software_file}" ]
then
	status "Error: Cannot read software configuration file at ${software_file}"
	exit 1
fi

orchestration_tool="$(${AWK} -F':' '/^ORCHESTRATION_TOOL:/ {print $NF}' "${software_file}")"

if [ -z "${orchestration_tool}" ]
then
	status "Error: ORCHESTRATION_TOOL not found in ${software_file}"
	exit 1
fi

get_domains_script="${BUILD_HOME}/services/dns/linode/${orchestration_tool}/get_domains.sh"
get_record_ids_script="${BUILD_HOME}/services/dns/linode/${orchestration_tool}/get_record_ids.sh"

# Query the Linode DNS domain catalog via the active orchestration wrapper
set +e
domain_json="$("${get_domains_script}")"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ] || [ -z "${domain_json}" ]
then
	status "Failed to query domain management catalog or network timeout occurred."
	exit 1
fi

# Check the returned domain catalog payload for provider API error objects
if "${ECHO}" "${domain_json}" | "${JQ}" -e 'type == "object" and has("errors")' >/dev/null 2>&1
then
	err_msg="$(${ECHO} "${domain_json}" | ${JQ} -r '.errors[0].reason // .errors.reason // "Unknown API error parameters."')"
	status "Failed to retrieve domains list. Cloud Provider Reason: ${err_msg}"
	exit 1
fi

# Extract the matching domain zone ID (supporting both API .data[] and CLI .[] JSON shapes)
domain_id="$(${ECHO} "${domain_json}" | ${JQ} -r --arg dom "${domain_url}" '(if type == "object" and has("data") then .data else . end)[] | select(.domain == $dom) | .id // empty' 2>/dev/null)"

if [ -z "${domain_id}" ]
then
	status "Domain ID not found matching zone track string pattern: ${domain_url}"
	exit 1
fi

# Fetch all DNS records within the resolved domain zone
set +e
records_json="$("${get_record_ids_script}" "${domain_id}")"
records_exit_code="$?"
set -e

if [ "${records_exit_code}" -ne 0 ] || [ -z "${records_json}" ]
then
	status "Failed to get all record IDs from the DNS system for root domain ${domain_url} and sub domain ${sub_domain} (Network/Curl framework failure)."
	exit 1
fi

# Check the returned records payload for provider API error objects
if "${ECHO}" "${records_json}" | "${JQ}" -e 'type == "object" and has("errors")' >/dev/null 2>&1
then
	records_err_msg="$(${ECHO} "${records_json}" | ${JQ} -r '.errors[0].reason // .errors.reason // "Unknown DNS records lookup validation error."')"
	status "Failed to look up records in the DNS system. Cloud Provider Reason: ${records_err_msg}"
	exit 1
fi

# Filter records matching the target sub-domain name and extract their IDs
record_ids="$(${ECHO} "${records_json}" | ${JQ} -r --arg sub "${sub_domain}" '(if type == "object" and has("data") then .data else . end)[] | select(.name == $sub) | .id // empty')"

if [ -z "${record_ids}" ]
then
	status "DNS Record ID not found matching sub-domain pattern '${sub_domain}' within zone '${domain_url}'."
	exit 1
fi

"${ECHO}" "${record_ids}"
exit 0
