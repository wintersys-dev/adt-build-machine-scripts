#!/bin/sh
#: Name:        AdjustDBaaSFirewall.sh
#: Purpose:     Resolves active runtime paths and routes DBaaS firewall adjustments to the active provider.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       AdjustDBaaSFirewall.sh
#:              AdjustDBaaSFirewall.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] The target server type or role label used to scope firewall access.
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST
#:              - ${BUILD_HOME}/services/dbaas/<cloudhost>/AdjustDBaaSFirewall.sh
#:              - External binaries: cat, echo, grep, cut
#:              Exit Codes:
#:              0          Target handoff complete and DBaaS firewall adjusted successfully
#:              1          Missing arguments, unreadable configurations, or missing provider script
#:              *          Bubbled exit code from provider-specific AdjustDBaaSFirewall.sh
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

# Route status log entries to the centralized logging utility
status()
{
	"${log_status_messages_script}" "${1}" 2>/dev/null
}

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

adjust_d_baa_s_firewall_script="${BUILD_HOME}/services/database/dbaas/${CLOUDHOST}/AdjustDBaaSFirewall.sh"

# Locate and verify execution permissions on the provider-specific DBaaS firewall adjuster
script_path="${adjust_d_baa_s_firewall_script}"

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

# Execute the provider-specific DBaaS firewall adjuster with errexit paused to capture its exit code
set +e
"${script_path}"
exit_code="$?"
set -e

# Bubble up any non-zero exit code returned by the provider script
if [ "${exit_code}" -ne 0 ]
then
	status "Error: AdjustDBaaSFirewall.sh failed with exit code ${exit_code}." >&2
	exit "${exit_code}"
fi

exit 0
