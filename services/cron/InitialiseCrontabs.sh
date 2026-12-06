#!/bin/sh
#: Name:        InitialiseCrontabs.sh
#: Purpose:     Orchestrates the initialisation of all required root crontab entries for the Build Machine.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseCrontabs.sh
#:              InitialiseCrontabs.sh [-h|--help]
#:              Parameters:
#:              None
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - InitialiseUpdateAndUpgradeCron.sh
#:              - InitialiseRenewSSLCertificateCron.sh
#:              - InitialiseAuditSSHConnectionsCron.sh
#:              - InitialiseVirusScannerCron.sh
#:              - External binaries: cat, echo, grep, cut, touch, chmod, chown
#:              Exit Codes:
#:              0          All build machine crontab initialisers executed successfully
#:              1          Missing configuration, missing/non-executable cron initialiser, or execution failure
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

# Route status log entries to the centralized logging utility
status()
{
	"${log_status_messages_script}" "${1}" 2>/dev/null
}

# Ensure the root crontab spool file exists with strict ownership and permissions
root_crontab="/var/spool/cron/crontabs/root"
if [ ! -f "${root_crontab}" ]
then
	"${TOUCH}" "${root_crontab}"
	"${CHOWN}" root:crontab "${root_crontab}" 2>/dev/null || "${CHOWN}" root:root "${root_crontab}"
	"${CHMOD}" 600 "${root_crontab}"
fi

virus_scanner=""
if [ "$(${GREP} "^VIRUSSCANNER:*" ${BUILD_HOME}/configuration/software.dat)" != "" ]
then
	virus_scanner="InitialiseVirusScannerCron.sh"
fi

# Execute each build machine cron initialiser script sequentially with validation
cron_dir="${BUILD_HOME}/services/cron"
cron_scripts="InitialiseUpdateAndUpgradeCron.sh InitialiseRenewSSLCertificateCron.sh InitialiseAuditSSHConnectionsCron.sh ${virus_scanner}"

for script_name in ${cron_scripts}
do
	script_path="${cron_dir}/${script_name}"
	if [ ! -f "${script_path}" ] || [ ! -x "${script_path}" ]
	then
		status "Error: Cron initialiser script missing or not executable at ${script_path}"
		exit 1
	fi

	status "Initialising cron job via ${script_name}..."
	"${script_path}"
done

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"

logging=">> ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/cron_status.log 2>\&1"

"${CRONTAB}" -l | "${SED}" "/[^[:space:]]/s|\$| ${logging}|" | "${CRONTAB}" -

status "Success! All Build Machine crontabs initialised."
exit 0
