#!/bin/sh
#: Name:        InitialiseSnapshots.sh
#: Purpose:     Retrieves snapshot metadata, SSH keys, and credentials from the datastore when building from whole-machine snapshots.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseSnapshots.sh [-h|--help]
#:              Parameters:
#:              None
#:              Environment:
#:              BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:              Dependencies:
#:              - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:              - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:              - ${BUILD_HOME}/helpers/services/SetVariableValue.sh
#:              - ${BUILD_HOME}/services/datastore/operations/GetFromDatastore.sh
#:              - External binaries: echo, grep, cut, cat, pwd, mkdir, touch, awk, tar, chmod
#:              Exit Codes:
#:              0          Snapshot metadata, keys, and credentials retrieved cleanly or skipped when not building from snapshot
#:              1          Layout faults, missing configuration variables, or missing snapshot artifacts in datastore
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
get_from_datastore_script="${BUILD_HOME}/services/datastore/operations/GetFromDatastore.sh"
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

abort_build () {
	status "${1}"
	"${TOUCH}" /tmp/END_IT_ALL
	exit 1
}

# Extract snapshot and deployment configuration variables
build_from_snapshot="$("${get_variable_value_script}" BUILD_FROM_SNAPSHOT)"
website_url="$("${get_variable_value_script}" WEBSITE_URL)"
cloudhost="$("${get_variable_value_script}" CLOUDHOST)"
build_identifier="$("${get_variable_value_script}" BUILD_IDENTIFIER)"

if [ "${build_from_snapshot}" = "1" ]
then
	if [ -z "${website_url}" ] || [ -z "${cloudhost}" ] || [ -z "${build_identifier}" ]
	then
		abort_build "Missing required snapshot configuration (WEBSITE_URL, CLOUDHOST, or BUILD_IDENTIFIER)"
	fi

	status "Retrieving whole-machine snapshot metadata and keys from datastore for ${website_url}"

	snapshots_dir="${BUILD_HOME}/runtime/wholemachinesnapshots/${website_url}/snapshots"
	runtime_dir="${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}"
	keys_dir="${runtime_dir}/keys"
	credentials_dir="${runtime_dir}/credentials"

	"${MKDIR}" -p "${snapshots_dir}" "${keys_dir}" "${credentials_dir}"

	# Download snapshot metadata and key archive from datastore (allowing optional candidate files)
	for snap_artifact in \
	"snapshot_ids.dat" \
	"db_credentials.dat.candidate" \
	"db_credentials.dat" \
	"credentials.dat" \
	"keys.tar.gz"
	do
		set +e
		"${get_from_datastore_script}" "snap" "${snap_artifact}" "${snapshots_dir}"
		set -e
	done

	if [ ! -f "${snapshots_dir}/snapshot_ids.dat" ]
	then
		abort_build "Required snapshot metadata file missing at ${snapshots_dir}/snapshot_ids.dat"
	fi

	if [ ! -f "${snapshots_dir}/keys.tar.gz" ]
	then
		abort_build "Required snapshot SSH keys archive missing at ${snapshots_dir}/keys.tar.gz"
	fi

	if [ ! -f "${snapshots_dir}/credentials.dat" ]
	then
		abort_build "Required snapshot credentials file missing at ${snapshots_dir}/credentials.dat"
	fi

	webserver_snapshot_id="$(${GREP} 'webserver' "${snapshots_dir}/snapshot_ids.dat" | "${AWK}" -F':' '{print $NF}')"
	status "Resolved webserver snapshot ID: ${webserver_snapshot_id}"

	"${TAR}" -xzf "${snapshots_dir}/keys.tar.gz" -C "${keys_dir}"
	"${CHMOD}" 700 "${keys_dir}"
	"${CHMOD}" 600 "${keys_dir}"/* 2>/dev/null || true

	server_user="$(${GREP} '^USERNAME:' "${snapshots_dir}/credentials.dat" | "${AWK}" -F':' '{print $NF}')"
	server_user_password="$(${GREP} '^PASSWORD:' "${snapshots_dir}/credentials.dat" | "${AWK}" -F':' '{print $NF}')"

	if [ -z "${server_user}" ] || [ -z "${server_user_password}" ]
	then
		abort_build "Failed to parse valid SERVER_USER or SERVER_USER_PASSWORD from ${snapshots_dir}/credentials.dat"
	fi

	"${ECHO}" "${server_user}" > "${credentials_dir}/SERVERUSER"
	"${ECHO}" "${server_user_password}" > "${credentials_dir}/SERVERUSERPASSWORD"
	"${CHMOD}" 600 "${credentials_dir}/SERVERUSER" "${credentials_dir}/SERVERUSERPASSWORD"

	"${set_variable_value_script}" "SERVER_USER=${server_user}"
	"${set_variable_value_script}" "SERVER_USER_PASSWORD=${server_user_password}"
fi

exit 0
