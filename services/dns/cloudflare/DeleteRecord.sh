#!/bin/sh
#: Name:        DeleteRecord.sh
#: Purpose:     Deletes an active DNS record entry from a Cloudflare zone matrix.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DeleteRecord.sh <record_id> <website_url>
#:              DeleteRecord.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] The unique Cloudflare platform identifier of the target DNS record.
#:              $2         [Required] The target Fully Qualified Domain Name (e.g. "://example.com").
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - GetZoneID.sh / CreateZone.sh
#:              - ${BUILD_HOME}/configuration/software.dat
#:              - ${BUILD_HOME}/services/dns/cloudflare/<orchestration_tool>/delete_record.sh
#:              - External binaries: cat, echo, cut, grep, awk, jq
#:              Exit Codes:
#:              0          Cloudflare DNS record entry successfully deleted and verified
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
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
get_zone_id_script="${BUILD_HOME}/services/dns/GetZoneID.sh"
create_zone_script="${BUILD_HOME}/services/dns/CreateZone.sh"

# Route status log entries to the centralized logging utility
status()
{
	"${log_status_messages_script}" "${1}"
}

# Validate that both record ID and website URL arguments were provided
if [ -z "${1}" ] || [ -z "${2}" ]
then
	status "Error: Record ID and Website URL parameters are required."
	status "Usage: $0 <record_id> <website_url>"
	exit 1
fi

record_id="${1}"
website_url="${2}"

# Retrieve the active DNS provider choice from deployment context
DNS_CHOICE="$("${get_variable_value_script}" DNS_CHOICE)"

if [ -z "${DNS_CHOICE}" ]
then
	status "Error: Failed to fetch required context variables (DNS_CHOICE)."
	exit 1
fi

# Isolate the apex root zone domain from the FQDN
zone_name="$(${ECHO} "${website_url}" | ${CUT} -d'.' -f2-)"
# Look up the Cloudflare zone ID, creating the authoritative zone if it does not yet exist
set +e
zone_id="$("${get_zone_id_script}" "${zone_name}")"
set -e

if [ -z "${zone_id}" ]
then
	status "Zone ID empty for '${zone_name}'. Spawning authoritative zone layout..."
	"${create_zone_script}" "${website_url}"
	zone_id="$("${get_zone_id_script}" "${zone_name}")"

	if [ -z "${zone_id}" ]
	then
		status "Error: Failed to verify zone ID allocation for '${zone_name}' after provisioning step."
		exit 1
	fi
fi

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

if [ ! -d "${BUILD_HOME}/services/dns/${DNS_CHOICE}/${orchestration_tool}" ]
then
	orchestration_tool="api"
fi

delete_record_script="${BUILD_HOME}/services/dns/cloudflare/${orchestration_tool}/delete_record.sh"

# Dispatch the record deletion request to the active Cloudflare orchestration wrapper
set +e
response="$("${delete_record_script}" "${zone_id}" "${record_id}")"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ] || [ -z "${response}" ]
then
	status "Failed to delete record from DNS system with id: ${record_id} and url: ${website_url} (Network/Curl connection error)."
	exit 1
fi

# Verify that Cloudflare reported success and did not return validation or token errors
if "${ECHO}" "${response}" | "${JQ}" -e '.success == false or .errors and (.errors | length > 0)' >/dev/null 2>&1
then
	err_msg="$(${ECHO} "${response}" | ${JQ} -r '.errors[0].message // "Unknown Cloudflare entry deletion validation error."')"
	status "Failed to delete record from DNS system. Cloud Provider Reason: ${err_msg}"
	exit 1
fi

status "Cloudflare DNS record entry successfully expunged: ID ${record_id} removed from zone ${zone_name}."
exit 0
