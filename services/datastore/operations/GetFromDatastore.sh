#!/bin/sh
#: Name:        GetFromDatastore.sh
#: Purpose:     Resolves target S3 bucket naming topologies by classification and retrieves a specific object from the primary datastore.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       GetFromDatastore.sh <bucket_type> <file_to_get> <destination> [additional_specifier]
#:              GetFromDatastore.sh [-h|--help]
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

datastore_cache_script="${BUILD_HOME}/services/datastore/operations/DatastoreCache.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
resolve_bucket_name_script="${BUILD_HOME}/services/datastore/operations/ResolveBucketName.sh"
perform_get_from_datastore_script="${BUILD_HOME}/services/datastore/operations/${datastore_tool}/PerformGetFromDatastore.sh"

# Validate mandatory positional parameters
if [ -z "${1}" ] || [ -z "${2}" ] || [ -z "${3}" ]
then
	status "Error: 3 required arguments (<bucket_type> <file_to_get> <destination>) and 1 optional argument ([additional_specifier]) expected."
	exit 1
fi

bucket_type="${1}"
file_to_get="${2}"
destination="${3}"
additional_specifier="${4}"

# Serve fresh cached object immediately if available
if [ -x "${datastore_cache_script}" ] && [ -d "${destination}" ]
then
	if "${datastore_cache_script}" get "${bucket_type}" "${file_to_get}" "${destination}" "${additional_specifier}"
	then
		exit 0
	fi
fi

# Retrieve required deployment context variables
WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"
DNS_CHOICE="$("${get_variable_value_script}" DNS_CHOICE)"
SSL_GENERATION_SERVICE="$("${get_variable_value_script}" SSL_GENERATION_SERVICE)"
SERVER_USER="$("${get_variable_value_script}" SERVER_USER)"

if [ -z "${WEBSITE_URL}" ]
then
	status "Error: Failed to fetch required context variable WEBSITE_URL."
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

get_object_driver="${perform_get_from_datastore_script}"
if [ ! -f "${get_object_driver}" ] || [ ! -x "${get_object_driver}" ]
then
	status "Error: Datastore object retrieval driver missing or not executable at ${get_object_driver}"
	exit 1
fi

target_object="${active_bucket}/${file_to_get}"

status "Retrieving datastore object '${target_object}' to '${destination}'..." "no"
set +e
"${get_object_driver}" "${target_object}" "${destination}"
driver_rc=$?
set -e

if [ "${driver_rc}" -ne 0 ]
then
	# Stale-if-error fallback: serve expired cached copy if S3 is temporarily unreachable
	if [ -x "${datastore_cache_script}" ] && [ -d "${destination}" ] && "${datastore_cache_script}" stale-get "${bucket_type}" "${file_to_get}" "${destination}" "${additional_specifier}"
	then
		exit 0
	fi
	exit "${driver_rc}"
fi

# Update local cache after successful S3 download
if [ -x "${datastore_cache_script}" ]
then
	if [ -d "${destination}" ]
	then
		fetched_file="${destination}/$(${BASENAME} "${file_to_get}")"
	else
		fetched_file="${destination}"
	fi
	"${${datastore_cache_script}}" set "${bucket_type}" "${file_to_get}" "${fetched_file}" "${additional_specifier}" || true
fi

status "Success! Completed datastore object retrieval for '${target_object}'." "no"
exit 0
