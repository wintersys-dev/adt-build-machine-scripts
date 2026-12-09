#!/bin/sh
#: Name:        ObtainFileContentsFromDatastore.sh
#: Purpose:     Resolves target S3 bucket naming topologies by classification and retrieves the contents of a specific object from the primary datastore.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ObtainFileContentsFromDatastore.sh <bucket_type> <file_to_obtain> [additional_specifier]
#:              ObtainFileContentsFromDatastore.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] Target bucket classification type (e.g., ssl, config, asset, backup-web, backup-db, ad-hoc)
#:              $2         [Required] Specific file name or relative object path to retrieve within the bucket
#:              $3         [Optional] Contextual tracking suffix or explicit bucket name for "ad-hoc" mode
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - ${BUILD_HOME}/configuration/software.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - ${BUILD_HOME}/services/datastore/operations/ResolveBucketName.sh
#:              - ${BUILD_HOME}/services/datastore/operations/<datastore_tool>/ObtainFileFromDatastore.sh
#:              - External binaries: cat, echo, grep, cut, awk
#:              Exit Codes:
#:              0          Datastore object target resolution and retrieval completed successfully
#:              1          Missing configuration, invalid arguments, unsupported bucket type, or retrieval failure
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

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
resolve_bucket_name_script="${BUILD_HOME}/services/datastore/operations/ResolveBucketName.sh"
perform_obtain_file_contents_from_datastore_script="${BUILD_HOME}/services/datastore/operations/${datastore_tool}/PerformObtainFileContentsFromDatastore.sh"

# Validate mandatory positional parameters
if [ -z "${1}" ] || [ -z "${2}" ]
then
	status "Error: 2 required arguments (<bucket_type> <file_to_obtain>) and 1 optional argument ([additional_specifier]) expected."
	exit 1
fi

bucket_type="${1}"
file_to_obtain="${2}"
additional_specifier="${3}"

# Disallow "root" shortcut since a specific object key is required for retrieval
if [ "${file_to_obtain}" = "root" ]
then
	status "Error: Cannot retrieve 'root'; a specific target object path is required."
	exit 1
fi

# Retrieve required deployment context variables
WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"
DNS_CHOICE="$("${get_variable_value_script}" DNS_CHOICE)"
SSL_GENERATION_SERVICE="$("${get_variable_value_script}" SSL_GENERATION_SERVICE)"

if [ -z "${WEBSITE_URL}" ]
then
	status "Error: Failed to fetch required context variable WEBSITE_URL."
	exit 1
fi

if [ ! -f "${resolve_bucket_name_script}" ] || [ ! -x "${resolve_bucket_name_script}" ]
then
	status "Error: Bucket resolver script missing or not executable at ${resolve_bucket_name_script}"
	exit 1
fi

active_bucket="$("${resolve_bucket_name_script}" "${bucket_type}" "${additional_specifier}")"

if [ ! -f "${perform_obtain_file_contents_from_datastore_script}" ] || [ ! -x "${perform_obtain_file_contents_from_datastore_script}" ]
then
	status "Error: Datastore object retrieval driver missing or not executable at ${perform_obtain_file_contents_from_datastore_script}"
	exit 1
fi

target_object="${active_bucket}/${file_to_obtain}"

status "Retrieving datastore object '${target_object}'..." "no"
"${perform_obtain_file_contents_from_datastore_script}" "${target_object}"

status "Success! Completed datastore object retrieval for '${target_object}'." "no"
exit 0
