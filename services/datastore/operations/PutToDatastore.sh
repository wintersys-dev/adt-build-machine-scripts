#!/bin/sh
#: Name:        PutToDatastore.sh
#: Purpose:     Resolves target S3 bucket naming topologies by classification and uploads a local file or directory locally or across distributed nodes.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       PutToDatastore.sh <bucket_type> <file_to_put> <place_to_put> <mode> <delete> [additional_specifier]
#:              PutToDatastore.sh [-h|--help]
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
	"${log_status_messages_script}" "${1}" "${2}" 2>/dev/null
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
perform_put_to_datastore_script="${BUILD_HOME}/services/datastore/operations/${datastore_tool}/PerformPutToDatastore.sh"
datastore_cache_script="${BUILD_HOME}/services/datastore/operations/DatastoreCache.sh"

# Validate mandatory positional parameters
if [ -z "${1}" ] || [ -z "${2}" ] || [ -z "${3}" ] || [ -z "${4}" ] || [ -z "${5}" ]
then
	status "Error: 5 required arguments (<bucket_type> <file_to_put> <place_to_put> <mode> <delete>) and 1 optional argument ([additional_specifier]) expected."
	exit 1
fi

bucket_type="${1}"
file_to_put="${2}"
place_to_put="${3}"
mode="${4}"
delete="${5}"
additional_specifier="${6}"

# Validate topology mode argument
if [ "${mode}" != "local" ] && [ "${mode}" != "distributed" ]
then
	status "Error: Invalid topology mode '${mode}'. Must be 'local' or 'distributed'."
	exit 1
fi

work_area="${BUILD_HOME}/runtime/datastore_workarea"
if [ ! -d "${work_area}" ]
then
	"${MKDIR}" -p "${work_area}"
fi

if [ ! -f "${file_to_put}" ]
then
	"${TOUCH}" "${work_area}/${file_to_put}"
	file_to_put_with_path="${work_area}/${file_to_put}"
else
	file_to_put_with_path="${file_to_put}"
fi

# Validate that the local source path exists before proceeding
if [ ! -e "${file_to_put_with_path}" ]
then
	status "Error: Local source file or directory does not exist at '${file_to_put_with_path}'."
	exit 1
fi

# Reset target subpath to empty when "root" is requested
if [ "${place_to_put}" = "root" ]
then
	place_to_put=""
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

if [ ! -f "${resolve_bucket_name_script}" ] || [ ! -x "${resolve_bucket_name_script}" ]
then
	status "Error: Bucket resolver script missing or not executable at ${resolve_bucket_name_script}"
	exit 1
fi

active_bucket="$("${resolve_bucket_name_script}" "${bucket_type}" "${additional_specifier}")"

if [ ! -f "${perform_put_to_datastore_script}" ] || [ ! -x "${perform_put_to_datastore_script}" ]
then
	status "Error: Datastore upload driver missing or not executable at ${perform_put_to_datastore_script}"
	exit 1
fi

# Update local cache before upload driver potentially removes source file
cache_script="${datastore_cache_script}"
if [ -x "${cache_script}" ] && [ -f "${file_to_put_with_path}" ]
then
	clean_place="${place_to_put%/}"
	obj_name="$(${BASENAME} "${file_to_put_with_path}")"
	if [ -n "${clean_place}" ]
	then
		target_key="${clean_place}/${obj_name}"
	else
		target_key="${obj_name}"
	fi
	"${cache_script}" set "${bucket_type}" "${target_key}" "${file_to_put_with_path}" "${additional_specifier}" || true
fi

# Count the number of pipe-delimited S3 providers configured
pipe_count="$(${ECHO} "${S3_ACCESS_KEY}" | ${GREP} -Fo '|' | "${WC}" -l || true)"
no_tokens=$((pipe_count + 1))
count=1

target_destination="${active_bucket}/${place_to_put}"

# Execute datastore upload locally (node 1) or across all distributed S3 nodes
if [ "${mode}" = "local" ]
then
	status "Uploading '${file_to_put_with_path}' to '${target_destination}' in local mode (node 1)..." "no"
	"${perform_put_to_datastore_script}" "${file_to_put_with_path}" "${target_destination}" "${delete}" "${count}"
elif [ "${mode}" = "distributed" ]
then
	pids=""
	failed="0"
	while [ "${count}" -le "${no_tokens}" ]
	do
		status "Uploading '${file_to_put_with_path}' to '${target_destination}' on node ${count} of ${no_tokens}..." "no"
		"${perform_put_to_datastore_script}" "${file_to_put_with_path}" "${target_destination}" "no" "${count}" &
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
		status "Error: One or more distributed upload workers failed for '${target_destination}'."
		exit 1
	fi
	if [ "${delete}" = "yes" ] && [ -f "${file_to_put_with_path}" ]
	then
		"${RM}" -f "${file_to_put_with_path}"
	fi
fi
