#!/bin/sh
#: Name:        PerformListFromDatastore.sh
#: Purpose:     Lists and parses individual object basenames from a target S3 bucket or sub-path via rclone using the primary cluster profile.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       PerformListFromDatastore.sh <file_to_list>
#:              PerformListFromDatastore.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Target S3 bucket pathway or object path to inspect (wildcards are stripped)
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - /root/.config/rclone/rclone.conf-1
#:              - LogStatusMessages.sh
#:              - External binaries: cat, echo, grep, cut, awk, sed, tr, rclone
#:              Exit Codes:
#:              0          Target datastore path queried and object basenames listed successfully
#:              1          Missing configuration, invalid arguments, missing rclone profile, or rclone execution failure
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
	"${log_status_messages_script}" "${1}"  "${2}" 2>/dev/null
}

# Validate mandatory positional parameters
if [ -z "${1}" ]
then
	"${ECHO}" "Error: 1 argument is required." >&2
	"${ECHO}" "Usage: $0 <file_to_list>" >&2
	status "Error: Script invoked with missing arguments."
	exit 1
fi

# Strip wildcard characters from the target path
file_to_list="$(${ECHO} "${1}" | ${TR} -d '*')"
if [ -z "${file_to_list}" ]
then
	"${ECHO}" "Error: Target path is empty after sanitisation." >&2
	status "Error: Target path resolved to empty string after wildcard removal."
	exit 1
fi

# Validate that rclone binary and primary configuration profile exist
if [ ! -x /usr/bin/rclone ]
then
	status "Error: Required binary ${RCLONE} missing or not executable."
	exit 1
fi

cfg_file="/root/.config/rclone/rclone.conf-1"
if [ ! -r "${cfg_file}" ]
then
	"${ECHO}" "Error: Configuration profile ${cfg_file} not found." >&2
	status "Error: Profile configuration file missing or unreadable at ${cfg_file}"
	exit 1
fi

# Extract and validate the S3 endpoint URL from the primary rclone configuration profile
host_base="$(${GREP} "^endpoint" "${cfg_file}" | ${AWK} -F'=' '{print $NF}' | "${TR}" -d ' ' || true)"
if [ -z "${host_base}" ]
then
	status "Error: Failed to extract endpoint from ${cfg_file}"
	exit 1
fi

# Query S3 objects via rclone and isolate exit code separately from downstream formatting
set +e
rclone_raw_output="$(${RCLONE} --config "${cfg_file}" --s3-endpoint "${host_base}" ls "s3:${file_to_list}" 2>/dev/null)"
rclone_status=$?
set -e

if [ "${rclone_status}" -ne 0 ]
then
	"${ECHO}" "Failed to list file ${file_to_list} from datastore" >&2
	status "Error: rclone failed to list objects at s3:${file_to_list} (Exit code: ${rclone_status})"
	exit 1
fi

if [ -n "${rclone_raw_output}" ]
then
	"${ECHO}" "${rclone_raw_output}" | "${AWK}" '{print $NF}' | "${SED}" 's|s3://||' | "${AWK}" -F'/' '{print $NF}'
fi

exit 0
