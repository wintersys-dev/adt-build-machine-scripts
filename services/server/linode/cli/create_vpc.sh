#!/bin/sh
#: Name:        create_vpc.sh
#: Purpose:     Provisions a Linode Virtual Private Cloud (VPC) network via linode-cli.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       create_vpc.sh <vpc_cli_payload>
#:              create_vpc.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] CLI arguments or JSON payload defining VPC specification details.
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - External binaries: cat, echo, grep, cut, linode-cli
#:              Exit Codes:
#:              0          Target VPC network topology provisioned cleanly
#:              1          Missing arguments, layout faults, or context variable errors
#:              *          Bubbled exit code from linode-cli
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

# Validate that the required VPC configuration payload argument was provided
if [ -z "${1}" ]
then
	status "Error: VPC configuration payload argument is required."
	status "Usage: $0 <vpc_cli_payload>"
	exit 1
fi

vpc_payload="${1}"

# Retrieve the cloud provider authentication token from the active deployment context
TOKEN="$("${get_variable_value_script}" TOKEN)"

if [ -z "${TOKEN}" ]
then
	status "Error: Failed to fetch required context variables (TOKEN)."
	exit 1
fi

# Export the API token temporarily for linode-cli execution
export LINODE_CLI_TOKEN="${TOKEN}"

# Execute the VPC creation call with errexit paused to capture the CLI exit code
set +e
/usr/local/bin/linode-cli --no-defaults --json vpcs create ${vpc_payload}
exit_code="$?"
set -e

# Clear the sensitive token variable immediately after the CLI call finishes
unset LINODE_CLI_TOKEN

# Bubble up any non-zero exit code thrown by linode-cli
if [ "${exit_code}" -ne 0 ]
then
	status "Error: linode-cli vpcs create failed with exit code ${exit_code}."
	exit "${exit_code}"
fi

status "Success: Linode VPC instance provisioned cleanly."
exit 0
