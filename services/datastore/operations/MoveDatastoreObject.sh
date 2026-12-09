#!/bin/sh
#: Name:        MoveDatastoreObject.sh
#: Purpose:     Resolves target S3 bucket naming topologies by classification and moves, copies, or renames an object locally or across distributed nodes.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       MoveDatastoreObject.sh <bucket_type> <original_object> <new_object> <mode> [additional_specifier]
#:              MoveDatastoreObject.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Target bucket classification type (e.g., ssl, config, asset, backup-web, backup-db, ad-hoc)
#:              $2         [Required] Source object path within the target S3 bucket
#:              $3         [Required] Destination object path or new filename within the target S3 bucket
#:              $4         [Required] Execution topology mode ("local" or "distributed")
#:              $5         [Optional] Contextual tracking suffix or explicit bucket name for "ad-hoc" mode
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - ${BUILD_HOME}/configuration/software.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - ${BUILD_HOME}/services/datastore/operations/<datastore_tool>/PerformMoveDatastoreObject.sh
#:              - External binaries: cat, echo, grep, cut, sed, awk, wc
#:              Exit Codes:
#:              0          Datastore object target resolution and move completed successfully
#:              1          Missing configuration, invalid arguments, unsupported bucket/mode, or move failure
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

status()
{
	"${log_status_messages_script}" "${1}"  "${2}" 2>/dev/null
}

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
resolve_bucket_name_script="${BUILD_HOME}/services/datastore/operations/ResolveBucketName.sh"
perform_move_datastore_object_script="${BUILD_HOME}/services/datastore/operations/${datastore_tool}/PerformMoveDatastoreObject.sh"

# Route status log entries to the centralized logging utility


# Validate mandatory positional parameters
if [ -z "${1}" ] || [ -z "${2}" ] || [ -z "${3}" ] || [ -z "${4}" ]
then
	status "Error: 4 required arguments (<bucket_type> <original_object> <new_object> <mode>) and 1 optional argument ([additional_specifier]) expected."
	exit 1
fi

bucket_type="${1}"
original_object="${2}"
new_object="${3}"
mode="${4}"
additional_specifier="${5}"

# Validate topology mode argument
if [ "${mode}" != "local" ] && [ "${mode}" != "distributed" ]
then
	status "Error: Invalid topology mode '${mode}'. Must be 'local' or 'distributed'."
	exit 1
fi

# Retrieve required deployment context variables
S3_ACCESS_KEY="$("${get_variable_value_script}" S3_ACCESS_KEY)"
WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"
DNS_CHOICE="$("${get_variable_value_script}" DNS_CHOICE)"
SSL_GENERATION_SERVICE="$("${get_variable_value_script}" SSL_GENERATION_SERVICE)"

if [ -z "${S3_ACCESS_KEY}" ] || [ -z "${WEBSITE_URL}" ]
then
	status "Error: Failed to fetch required context variables (S3_ACCESS_KEY or WEBSITE_URL)."
	exit 1
fi

if [ ! -f "${resolve_bucket_name_script}" ] || [ ! -x "${resolve_bucket_name_script}" ]
then
	status "Error: Bucket resolver script missing or not executable at ${resolve_bucket_name_script}"
	exit 1
fi

active_bucket="$("${resolve_bucket_name_script}" "${bucket_type}" "${additional_specifier}")"

# Resolve the active datastore tool from software.dat and validate its object move driver
software_file="${BUILD_HOME}/configuration/software.dat"
if [ ! -r "${software_file}" ]
then
	status "Error: Software configuration file missing or unreadable at ${software_file}"
	exit 1
fi

datastore_tool="$(${GREP} "^DATASTORETOOL:" "${software_file}" | ${AWK} -F':' '{print $2}' || true)"
if [ -z "${datastore_tool}" ]
then
	status "Error: DATASTORETOOL is not defined in ${software_file}"
	exit 1
fi

if [ ! -f "${perform_move_datastore_object_script}" ] || [ ! -x "${perform_move_datastore_object_script}" ]
then
	status "Error: Datastore object move driver missing or not executable at ${perform_move_datastore_object_script}"
	exit 1
fi

# Count the number of pipe-delimited S3 providers configured
pipe_count="$(${ECHO} "${S3_ACCESS_KEY}" | ${GREP} -Fo '|' | "${WC}" -l || true)"
no_tokens=$((pipe_count + 1))
count=1

source_path="${active_bucket}/${original_object}"
dest_path="${active_bucket}/${new_object}"

# Execute datastore object move locally (node 1) or across all distributed S3 nodes
if [ "${mode}" = "local" ]
then
	status "Moving datastore object '${source_path}' to '${dest_path}' in local mode (node 1)..." "no"
	"${perform_move_datastore_object_script}" "${source_path}" "${dest_path}" "${count}"
elif [ "${mode}" = "distributed" ]
then
	pids=""
	failed="0"
	while [ "${count}" -le "${no_tokens}" ]
	do
		status "Moving datastore object '${source_path}' to '${dest_path}' on node ${count} of ${no_tokens}..." "no"
		"${perform_move_datastore_object_script}" "${source_path}" "${dest_path}" "${count}" &
		pids="${pids} $!"
		count=$((count + 1))
	done
	for pid in ${pids}
	do
		if ! wait "${pid}"
		then
			failed="1"
		fi
	done
	if [ "${failed}" = "1" ]
	then
		status "Error: One or more distributed move workers failed for '${source_path}' -> '${dest_path}'."
		exit 1
	fi
fi
