#!/bin/sh
#: Name:        PerformMoveDatastoreObject.sh
#: Purpose:     Moves or renames an S3 object server-side via rclone using a targeted cluster profile.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       PerformMoveDatastoreObject.sh <original_object> <new_object> <count>
#:              PerformMoveDatastoreObject.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Source S3 bucket pathway and object key to relocate
#:              $2         [Required] Destination S3 bucket pathway and target object key
#:              $3         [Required] Integer configuration ID selecting the rclone profile suffix (/root/.config/rclone/rclone.conf-<count>)
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - /root/.config/rclone/rclone.conf-<count>
#:              - LogStatusMessages.sh
#:              - External binaries: cat, echo, grep, cut, awk, tr, rclone
#:              Exit Codes:
#:              0          Target S3 object moved or renamed successfully
#:              1          Missing configuration, invalid arguments, missing rclone profile, or move failure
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
if [ -z "${1}" ] || [ -z "${2}" ] || [ -z "${3}" ]
then
	"${ECHO}" "Error: 3 arguments are required." >&2
	"${ECHO}" "Usage: $0 <original_object> <new_object> <count>" >&2
	status "Error: Script invoked with missing arguments."
	exit 1
fi

original_object="${1}"
new_object="${2}"
count="${3}"

# Validate that rclone binary and target configuration profile exist
if [ ! -x /usr/bin/rclone ]
then
	status "Error: Required binary ${RCLONE} missing or not executable."
	exit 1
fi

cfg_file="/root/.config/rclone/rclone.conf-${count}"
if [ ! -r "${cfg_file}" ]
then
	"${ECHO}" "Error: Configuration profile ${cfg_file} not found." >&2
	status "Error: Profile configuration file missing or unreadable at ${cfg_file}"
	exit 1
fi

# Extract and validate the S3 endpoint URL from the rclone configuration profile
host_base="$(${GREP} "^endpoint" "${cfg_file}" | ${AWK} -F'=' '{print $NF}' | "${TR}" -d ' ' || true)"
if [ -z "${host_base}" ]
then
	status "Error: Failed to extract endpoint from ${cfg_file}"
	exit 1
fi

# Move or rename the target S3 object server-side via rclone
status "Moving S3 object 's3:${original_object}' to 's3:${new_object}' via profile ${count}..." "no"
set +e
"${RCLONE}" --config "${cfg_file}" --s3-endpoint "${host_base}" moveto "s3:${original_object}" "s3:${new_object}" >/dev/null 2>&1
rclone_status=$?
set -e

if [ "${rclone_status}" -ne 0 ]
then
	"${ECHO}" "Failed to move object ${original_object} to object ${new_object}" >&2
	status "Error: rclone failed to move object s3:${original_object} to s3:${new_object} (Exit code: ${rclone_status})"
	exit 1
fi

status "Success! Moved S3 object 's3:${original_object}' to 's3:${new_object}' on profile ${count}." "no"
exit 0
