#!/bin/sh
#: Name:        GetReleaseAsset.sh
#: Purpose:     Orchestrates downloading a binary release asset across configured Git providers.
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     1.0
#:
#: Usage:       GetReleaseAsset.sh <repository_name> <release_tag> <asset_name> <output_path> [repository_provider] [repository_ownername]
#:              GetReleaseAsset.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] The name/slug of the target repository.
#:              $2         [Required] The release tag name (e.g., v1.0.0).
#:              $3         [Required] The release asset filename (e.g., wintersys-adt-webserver-debian13-amd64.qcow2).
#:              $4         [Required] Local destination path to write the downloaded file.
#:              $5         [Optional] The Git provider name (defaults to APPLICATION_REPOSITORY_PROVIDER).
#:              $6         [Optional] The repository owner/org name (defaults to APPLICATION_REPOSITORY_OWNER).
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:              - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:              - ${BUILD_HOME}/services/git/${repository_provider}/GetReleaseAsset.sh
#:              Exit Codes:
#:              0          Release asset downloaded cleanly to <output_path>
#:              1          Missing arguments, layout faults, missing/non-executable sub-driver, or download failure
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

if [ -r /home/buildhome.dat ]
then
	BUILD_HOME="$(cat /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

	if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]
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
	"${log_status_messages_script}" "${1}" 2>/dev/null >&2
}

if [ -z "${1:-}" ] || [ -z "${2:-}" ] || [ -z "${3:-}" ] || [ -z "${4:-}" ]
then
	status "Error: 4 arguments are required with 2 optional arguments."
	status "Usage: $0 <repository_name> <release_tag> <asset_name> <output_path> [repository_provider] [repository_ownername]"
	exit 1
fi

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

repository_name="${1}"
release_tag="${2}"
asset_name="${3}"
output_path="${4}"

if [ -n "${5:-}" ]; then
	repository_provider="${5}"
else
	repository_provider="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_PROVIDER')"
fi

if [ -n "${6:-}" ]; then
	repository_ownername="${6}"
else
	repository_ownername="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_OWNER')"
fi

if [ -z "${APPLICATION_REPOSITORY_TOKEN:-}" ]; then
	APPLICATION_REPOSITORY_TOKEN="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_TOKEN' 2>/dev/null || true)"
fi

if [ -n "${APPLICATION_REPOSITORY_TOKEN}" ] && [ "${APPLICATION_REPOSITORY_TOKEN}" != "none" ]; then
	export APPLICATION_REPOSITORY_TOKEN
fi

get_release_asset_script="${BUILD_HOME}/services/git/${repository_provider}/GetReleaseAsset.sh"

if [ ! -f "${get_release_asset_script}" ]
then
	status "Error: Git provider release retrieval script not found at ${get_release_asset_script}"
	exit 1
fi

if [ ! -x "${get_release_asset_script}" ]
then
	status "Error: Git provider script at ${get_release_asset_script} is not executable."
	exit 1
fi

set +e
"${get_release_asset_script}" "${repository_name}" "${repository_ownername}" "${release_tag}" "${asset_name}" "${output_path}"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ]
then
	status "Error: ${get_release_asset_script} exited with error code ${exit_code}."
	exit 1
fi

exit 0
