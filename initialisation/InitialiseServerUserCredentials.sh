#!/bin/sh
#: Name:        InitialiseServerUserCredentials.sh
#: Purpose:     Generates or restores bespoke server user credentials for the deployment and persists them to runtime storage and environment configuration.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseServerUserCredentials [-h|--help]
#:              Parameters:
#:              None
#:              Environment:
#:              BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:              Dependencies:
#:              - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:              - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:              - ${BUILD_HOME}/helpers/services/SetVariableValue.sh
#:              - External binaries: echo, grep, cut, cat, pwd, mkdir, chmod, awk, openssl, tr
#:              Exit Codes:
#:              0          Server user credentials initialised and stored cleanly
#:              1          Layout faults, missing configuration variables, or credential generation failure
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

# Resolve the build-machine toolkit root directory from the server tracking file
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
	"${ECHO}" "Build root configuration file missing at /home/buildhome.dat" >&2
	exit 1
fi

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
set_variable_value_script="${BUILD_HOME}/helpers/services/SetVariableValue.sh"

# Verify BUILD_HOME is set and points to a valid directory
if [ -z "${BUILD_HOME}" ] || [ ! -d "${BUILD_HOME}" ]
then
	"${ECHO}" "Build-machine toolkit root directory not found at ${BUILD_HOME}" >&2
	exit 1
fi

if [ "$(${PWD})" != "${BUILD_HOME}" ]
then
	cd "${BUILD_HOME}"
fi

status () {
	"${log_status_messages_script}" "${1}"
}

# Extract deployment and snapshot configuration variables
build_identifier="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
cloudhost="$("${get_variable_value_script}" CLOUDHOST)"
region="$("${get_variable_value_script}" REGION)"
build_from_snapshot="$("${get_variable_value_script}" BUILD_FROM_SNAPSHOT)"
website_url="$("${get_variable_value_script}" WEBSITE_URL)"

if [ -z "${cloudhost}" ] || [ -z "${build_identifier}" ]
then
	"${ECHO}" "Missing required configuration (CLOUDHOST or BUILD_IDENTIFIER)" >&2
	exit 1
fi

snapshot_creds="${BUILD_HOME}/runtime/wholemachinesnapshots/${website_url}/snapshots/credentials.dat"

# Reuse existing snapshot credentials or generate fresh random server user credentials
if [ "${build_from_snapshot}" = "1" ] && [ -f "${snapshot_creds}" ]
then
	status "Building from whole machine snapshots, server username and server password set to already existing values"
	server_user="$(${GREP} '^USERNAME:' "${snapshot_creds}" | "${AWK}" -F':' '{print $NF}')"
	server_user_password="$(${GREP} '^PASSWORD:' "${snapshot_creds}" | "${AWK}" -F':' '{print $NF}')"
else
	status "Performing a regular build (not from whole machine snapshots), server username and server password being freshly generated"
	server_user="X$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-18)X"
	server_user_password="$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-18)"
fi

if [ -z "${server_user}" ] || [ -z "${server_user_password}" ]
then
	"${ECHO}" "Failed to resolve or generate valid SERVER_USER / SERVER_USER_PASSWORD" >&2
	exit 1
fi

runtime_dir="${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}"
credentials_dir="${runtime_dir}/credentials"

if [ ! -d "${credentials_dir}" ]
then
	"${MKDIR}" -p "${credentials_dir}"
fi

"${ECHO}" "${server_user}" > "${credentials_dir}/SERVERUSER"
"${ECHO}" "${server_user_password}" > "${credentials_dir}/SERVERUSERPASSWORD"
"${CHMOD}" 600 "${credentials_dir}/SERVERUSER" "${credentials_dir}/SERVERUSERPASSWORD"

"${set_variable_value_script}" "SERVER_USER=${server_user}"
"${set_variable_value_script}" "SERVER_USER_PASSWORD=${server_user_password}"

"${ECHO}" "${region}" > "${runtime_dir}/CURRENTREGION"

exit 0
