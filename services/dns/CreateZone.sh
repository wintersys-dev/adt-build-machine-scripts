#!/bin/sh
#: Name:        CreateZone.sh
#: Purpose:     Routes DNS zone creation requests to the active DNS provider script.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       CreateZone.sh <zone_root_domain>
#:              CreateZone.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] The target website Fully Qualified Domain Name or URL string.
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - ${BUILD_HOME}/configuration/software.dat
#:              - ${BUILD_HOME}/services/dns/<dns_choice>/CreateZone.sh
#:              - External binaries: cat, echo, grep, cut, awk
#:              Exit Codes:
#:              0          Underlying DNS provider script executed cleanly
#:              1          Missing context paths, configuration faults, or missing provider script
#:              *          Bubbled exit code from provider-specific CreateZone.sh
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

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

# Retrieve the active DNS provider identifier from deployment context
DNS_CHOICE="$("${get_variable_value_script}" DNS_CHOICE)"

if [ -z "${DNS_CHOICE}" ]
then
	status "Error: DNS_CHOICE not set"
	exit 1
fi

create_zone_script="${BUILD_HOME}/services/dns/${DNS_CHOICE}/CreateZone.sh"

# Validate that the required website URL argument was provided
if [ -z "${1}" ]
then
	status "Error: 1 argument is required."
	status "Usage: $0 <website_domain e.g. www.domain.com>"
	exit 1
fi

website_url="${1}"

# Verify that the core software configuration file exists and is readable
software_file="${BUILD_HOME}/configuration/software.dat"
if [ ! -f "${software_file}" ] || [ ! -r "${software_file}" ]
then
	status "Error: Cannot read software configuration file at ${software_file}"
	exit 1
fi

# Locate and verify execution permissions on the provider-specific CreateZone.sh script
script_path="${create_zone_script}"

if [ ! -f "${script_path}" ]
then
	status "Error: Script not found at ${script_path}"
	exit 1
fi

if [ ! -x "${script_path}" ]
then
	status "Error: Script at ${script_path} is not executable."
	exit 1
fi

# Invoke the provider-specific DNS zone creation script with errexit paused
set +e
"${script_path}" "${website_url}"
exit_code="$?"
set -e

# Bubble up any non-zero exit code returned by the provider script
if [ "${exit_code}" -ne 0 ]
then
	status "Error: CreateZone.sh failed with exit code ${exit_code}"
	exit "${exit_code}"
fi

exit 0
