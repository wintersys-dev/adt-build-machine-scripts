#!/bin/sh
#: Name:        InitialiseUniqueConfigDatastore.sh
#: Purpose:     Creates a unique S3 configuration bucket for the active build cycle and logs its bucket URI.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseUniqueConfigDatastore [-h|--help]
#:              Parameters:
#:              None
#:              Environment:
#:              BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:              Dependencies:
#:              - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:              - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:              - ${BUILD_HOME}/services/datastore/operations/MountDatastore.sh
#:              - External binaries: echo, grep, cut, cat, pwd, sed, fold, head, tr
#:              Exit Codes:
#:              0          Configuration bucket mounted and verified cleanly
#:              1          Layout faults, missing configuration variables, or MountDatastore.sh failure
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
mount_datastore_script="${BUILD_HOME}/services/datastore/operations/MountDatastore.sh"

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

# Extract website, build identifier, and server user configuration variables
website_url="$("${get_variable_value_script}" WEBSITE_URL)"
build_identifier="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
server_user="$("${get_variable_value_script}" SERVER_USER)"

if [ -z "${website_url}" ] || [ -z "${build_identifier}" ] || [ -z "${server_user}" ]
then
	"${ECHO}" "Missing required configuration (WEBSITE_URL, BUILD_IDENTIFIER, or SERVER_USER)" >&2
	exit 1
fi

website_bucket="$(${ECHO} "${website_url}" | ${SED} 's|\.|\\-|g')"
identifier="$(${ECHO} "${server_user}" | ${FOLD} -w 4 | ${HEAD} -n 1 | ${TR} '[:upper:]' '[:lower:]')"

status "Creating a new configuration bucket for build (${build_identifier})"
"${mount_datastore_script}" "config" "local"

status "New configuration bucket is located at: (s3://${website_bucket}-config-${identifier}) for you"

exit 0
