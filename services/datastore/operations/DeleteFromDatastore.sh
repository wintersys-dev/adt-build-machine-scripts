#!/bin/sh
#: Name:        DeleteFromDatastore.sh
#: Purpose:     Resolves target S3 bucket naming topologies by classification and deletes a specific object locally or across distributed nodes.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DeleteFromDatastore.sh <bucket_type> <file_to_delete> <mode> [additional_specifier]
#:              DeleteFromDatastore.sh [-h|--help]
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
	"${log_status_messages_script}" "${1}"  "${2}"  2>/dev/null
}

# Resolve the active datastore tool from software.dat and validate its object delete driver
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

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
resolve_bucket_name_script="${BUILD_HOME}/services/datastore/operations/ResolveBucketName.sh"
perform_delete_from_datastore_script="${BUILD_HOME}/services/datastore/operations/${datastore_tool}/PerformDeleteFromDatastore.sh"
datastore_cache_script="${BUILD_HOME}/services/datastore/operations/DatastoreCache.sh"


# Validate mandatory positional parameters
if [ -z "${1}" ] || [ -z "${2}" ] || [ -z "${3}" ]
then
	status "Error: 3 required arguments (<bucket_type> <file_to_delete> <mode>) and 1 optional argument ([additional_specifier]) expected."
	exit 1
fi

bucket_type="${1}"
file_to_delete="${2}"
mode="${3}"
additional_specifier="${4}"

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
SERVER_USER="$("${get_variable_value_script}" SERVER_USER)"

if [ -z "${S3_ACCESS_KEY}" ] || [ -z "${WEBSITE_URL}" ]
then
	status "Error: Failed to fetch required context variables (S3_ACCESS_KEY or WEBSITE_URL)."
	exit 1
fi

TOKEN="$(${ECHO} "${SERVER_USER}" | ${FOLD} -w 4 | ${HEAD} -n 1 | ${TR} '[:upper:]' '[:lower:]')"

resolver_script="${resolve_bucket_name_script}"
if [ ! -f "${resolver_script}" ] || [ ! -x "${resolver_script}" ]
then
	status "Error: Bucket resolver script missing or not executable at ${resolver_script}"
	exit 1
fi

active_bucket="$("${resolver_script}" "${bucket_type}" "${additional_specifier}")"

delete_object_driver="${perform_delete_from_datastore_script}"
if [ ! -f "${delete_object_driver}" ] || [ ! -x "${delete_object_driver}" ]
then
	status "Error: Datastore object delete driver missing or not executable at ${delete_object_driver}"
	exit 1
fi

# Count the number of pipe-delimited S3 providers configured
pipe_count="$(${ECHO} "${S3_ACCESS_KEY}" | ${GREP} -Fo '|' | "${WC}" -l || true)"
no_tokens=$((pipe_count + 1))
count=1

target_object="${active_bucket}/${file_to_delete}"

# Execute datastore object deletion locally (node 1) or across all distributed S3 nodes
if [ "${mode}" = "local" ]
then
	status "Deleting datastore object '${target_object}' in local mode (node 1)..." "no"
	"${delete_object_driver}" "${target_object}" "${count}"
elif [ "${mode}" = "distributed" ]
then
	pids=""
	failed="0"
	while [ "${count}" -le "${no_tokens}" ]
	do
		status "Deleting datastore object '${target_object}' on node ${count} of ${no_tokens}..." "no"
		"${delete_object_driver}" "${target_object}" "${count}" &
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
		status "Error: One or more distributed object delete workers failed for '${target_object}'."
		exit 1
	fi
fi

# Invalidate deleted object and cached listings locally
cache_script="${datastore_cache_script}"
if [ -x "${cache_script}" ]
then
	"${cache_script}" invalidate "${bucket_type}" "${file_to_delete}" "${additional_specifier}" || true
fi

status "Success! Completed datastore object deletion for '${target_object}'." "no"
exit 0
