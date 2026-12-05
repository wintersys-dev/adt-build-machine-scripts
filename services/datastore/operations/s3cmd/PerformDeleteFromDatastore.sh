#!/bin/sh
#: Name:        PerformDeleteFromDatastore.sh
#: Purpose:     Deletes an individual S3 object or path via s3cmd using a targeted cluster profile, enabling recursive deletion when requested.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       PerformDeleteFromDatastore.sh <file_to_delete> <count>
#:              PerformDeleteFromDatastore.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] S3 bucket target pathway and specific object key to delete (appending "root" enables --recursive deletion)
#:              $2         [Required] Integer configuration ID selecting the s3cmd profile suffix (/root/.s3cfg-<count>)
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - /root/.s3cfg-<count>
#:              - LogStatusMessages.sh
#:              - External binaries: cat, echo, grep, cut, awk, tr, s3cmd
#:              Exit Codes:
#:              0          Target S3 object or path deleted successfully
#:              1          Missing configuration, invalid arguments, missing s3cmd profile, or deletion failure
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
if [ -z "${1}" ] || [ -z "${2}" ]
then
	"${ECHO}" "Error: 2 arguments are required." >&2
	"${ECHO}" "Usage: $0 <file_to_delete> <count>" >&2
	status "Error: Script invoked with missing arguments."
	exit 1
fi

file_to_delete="${1}"
count="${2}"

# Validate that s3cmd binary and target configuration profile exist
if [ ! -x /usr/bin/s3cmd ]
then
	status "Error: Required binary ${S3CMD} missing or not executable."
	exit 1
fi

cfg_file="/root/.s3cfg-${count}"
if [ ! -r "${cfg_file}" ]
then
	"${ECHO}" "Error: Configuration profile ${cfg_file} not found." >&2
	status "Error: Profile configuration file missing or unreadable at ${cfg_file}"
	exit 1
fi

# Extract and validate the S3 host_base from the s3cmd configuration profile
host_base="$(${GREP} "^host_base" "${cfg_file}" | ${AWK} -F'=' '{print $NF}' | "${TR}" -d ' ' || true)"
if [ -z "${host_base}" ]
then
	status "Error: Failed to extract host_base from ${cfg_file}"
	exit 1
fi

# Check for trailing "root" suffix to enable recursive deletion
recursive=""
if [ "${file_to_delete%root}" != "${file_to_delete}" ]
then
	file_to_delete="${file_to_delete%root}"
	recursive="--recursive"
fi

# Delete the target S3 object or path via s3cmd
status "Deleting S3 object 's3://${file_to_delete}' via profile ${count}..." "no"
set +e
if [ -n "${recursive}" ]
then
	"${S3CMD}" --recursive --force --config="${cfg_file}" --host="https://${host_base}" del "s3://${file_to_delete}" >/dev/null 2>&1
else
	"${S3CMD}" --force --config="${cfg_file}" --host="https://${host_base}" del "s3://${file_to_delete}" >/dev/null 2>&1
fi
s3cmd_status=$?
set -e

if [ "${s3cmd_status}" -ne 0 ]
then
	"${ECHO}" "Failed to delete file ${file_to_delete} from datastore" >&2
	status "Error: s3cmd failed to delete s3://${file_to_delete} (Recursive: ${recursive:-no}, Exit code: ${s3cmd_status})"
	exit 1
fi

status "Success! Deleted S3 object 's3://${file_to_delete}' on profile ${count}." "no"
exit 0
