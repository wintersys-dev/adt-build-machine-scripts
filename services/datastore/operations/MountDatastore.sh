#!/bin/sh
#: Name:        MountDatastore.sh
#: Purpose:     Resolves target S3 bucket naming topologies by classification and provisions or mounts the datastore locally or across distributed nodes.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       MountDatastore.sh <bucket_type> <mode> [additional_specifier]
#:              MountDatastore.sh [-h|--help]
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
set -x
set -e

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
perform_datastore_mount_script="${BUILD_HOME}/services/datastore/operations/${datastore_tool}/PerformDatastoreMount.sh"

status()
{
	"${log_status_messages_script}" "${1}"  "${2}"  2>/dev/null
}

if [ -z "${1}" ] || [ -z "${2}" ]
then
	status "Error: 2 required arguments (<bucket_type> <mode>) and 1 optional argument ([additional_specifier]) expected."
	exit 1
fi

bucket_type="${1}"
mode="${2}"
additional_specifier="${3}"

if [ "${mode}" != "local" ] && [ "${mode}" != "distributed" ]
then
	status "Error: Invalid topology mode '${mode}'. Must be 'local' or 'distributed'."
	exit 1
fi

S3_ACCESS_KEY="$("${get_variable_value_script}" S3_ACCESS_KEY)"
WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"
DNS_CHOICE="$("${get_variable_value_script}" DNS_CHOICE)"
SSL_GENERATION_SERVICE="$("${get_variable_value_script}" SSL_GENERATION_SERVICE)"
SERVER_USER="$("${get_variable_value_script}" SERVER_USER)"
CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"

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

mount_cache_dir="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/datastore_cache"
[ ! -d "${mount_cache_dir}" ] && "${MKDIR}" -p "${mount_cache_dir}"
mount_marker="${mount_cache_dir}/.mounted_${active_bucket}_${mode}"
if [ -f "${mount_marker}" ]
then
	exit 0
fi

if [ ! -f "${perform_datastore_mount_script}" ] || [ ! -x "${perform_datastore_mount_script}" ]
then
	status "Error: Datastore mount driver missing or not executable at ${perform_datastore_mount_script}"
	exit 1
fi

pipe_count="$(${ECHO} "${S3_ACCESS_KEY}" | ${GREP} -Fo '|' | "${WC}" -l || true)"
no_tokens=$((pipe_count + 1))
count=1

if [ "${mode}" = "local" ]
then
	status "Mounting datastore bucket '${active_bucket}' in local mode (node 1)..." "no"
	"${perform_datastore_mount_script}" "${active_bucket}" "${count}"
elif [ "${mode}" = "distributed" ]
then
	pids=""
	failed="0"
	while [ "${count}" -le "${no_tokens}" ]
	do
		status "Mounting datastore bucket '${active_bucket}' on node ${count} of ${no_tokens}..." "no"
		"${perform_datastore_mount_script}" "${active_bucket}" "${count}" &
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
		status "Error: One or more distributed mount workers failed for '${active_bucket}'."
		exit 1
	fi
fi

"${TOUCH}" "${mount_marker}"
status "Success! Completed datastore mount for '${active_bucket}'." "no"
exit 0
