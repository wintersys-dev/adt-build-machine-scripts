#!/bin/sh
#: Name:        ListServerIDs.sh
#: Purpose:     Resolves active vendor properties and routes queries to list server IDs by type.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ListServerIDs.sh <server_type>
#:              ListServerIDs.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] The targeted server architecture type or category classification label.
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST
#:              - External binaries: cat, echo, grep, cut
#:              Exit Codes:
#:              0          Target handoff complete and server engine IDs fetched successfully
#:              1          Missing arguments, unreadable configurations, or missing provider script
#:              *          Bubbled exit code from provider-specific ListServerIDs.sh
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
list_server_i_ds_script="${BUILD_HOME}/services/server/${CLOUDHOST}/ListServerIDs.sh"

# Route status log entries to the centralized logging utility
status()
{
	"${log_status_messages_script}" "${1}" 2>/dev/null
}

# Validate that the required target server type argument was provided
if [ -z "${1}" ]
then
	status "Error: Server type argument is required."
	status "Usage: $0 <server_type>"
	exit 1
fi

server_type="${1}"

# Read and validate the active cloud provider identifier
cloudhost_file="${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST"
if [ ! -f "${cloudhost_file}" ] || [ ! -r "${cloudhost_file}" ]
then
	status "Error: Cannot read active cloud host file at ${cloudhost_file}"
	exit 1
fi

CLOUDHOST="$(${CAT} "${cloudhost_file}")"

if [ -z "${CLOUDHOST}" ]
then
	status "Error: CLOUDHOST variable is empty."
	exit 1
fi

# Locate and verify execution permissions on the provider-specific ID list script
script_path="${list_server_i_ds_script}"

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

# Execute the provider-specific ID query with errexit paused to capture its output and exit code
set +e
result="$("${script_path}" "${server_type}" 2>/dev/null)"
exit_code="$?"
set -e

# Bubble up any non-zero exit code returned by the provider script
if [ "${exit_code}" -ne 0 ]
then
	status "Error: ListServerIDs.sh failed with exit code ${exit_code}." >&2
	exit "${exit_code}"
fi

# Filter out any residual error strings and print valid server IDs to stdout
if [ -n "${result}" ]
then
	result="$(${ECHO} "${result}" | ${GREP} -v 'Error' || true)"
	[ -n "${result}" ] && "${ECHO}" "${result}"
fi

exit 0
