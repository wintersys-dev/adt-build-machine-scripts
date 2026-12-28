#!/bin/sh
#: Name:        PublishRelease.sh
#: Purpose:     Orchestrates release asset publishing across configured Git providers.
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     1.0
#:
#: Usage:       PublishRelease.sh <repository_name> <release_tag> <file_path> [repository_provider] [repository_ownername]
#:              PublishRelease.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] The name/slug of the target repository.
#:              $2         [Required] The release tag name (e.g., v2026.12.28).
#:              $3         [Required] Local path to the release asset file to publish.
#:              $4         [Optional] The Git provider name (e.g. bitbucket, github, gitlab).
#:              $5         [Optional] The workspace or repository owner name.
#:              Environment:
#:              BUILD_HOME       Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:              - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:              - ${BUILD_HOME}/services/git/${repository_provider}/PublishRelease.sh
#:              - External binaries: cat, echo, grep, cut
#:              Exit Codes:
#:              0          Release asset published cleanly by provider sub-driver
#:              1          Missing arguments, layout faults, missing/non-executable sub-driver, or publish failure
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

# Resolve the toolkit root directory from the server tracking file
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
	"${log_status_messages_script}" "${1}" 2>/dev/null >&2
}

# Validate minimum required positional arguments
if [ -z "${1}" ] || [ -z "${2}" ] || [ -z "${3}" ]
then
	status "Error: 3 arguments are required with 2 optional arguments."
	status "Usage: $0 <repository_name> <release_tag> <file_path> [repository_provider] [repository_ownername]"
	exit 1
fi

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

repository_name="${1}"
release_tag="${2}"
file_path="${3}"
repository_provider="${4:-$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_PROVIDER')}"
repository_ownername="${5:-$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_OWNER')}"

if [ ! -r "${file_path}" ]
then
	status "Error: Release asset file not found or not readable at ${file_path}"
	exit 1
fi

publish_release_script="${BUILD_HOME}/services/git/${repository_provider}/PublishRelease.sh"

if [ ! -f "${publish_release_script}" ]
then
	status "Error: Git provider script not found at ${publish_release_script}"
	exit 1
fi

if [ ! -x "${publish_release_script}" ]
then
	status "Error: Git provider script at ${publish_release_script} is not executable."
	exit 1
fi

# Delegate publish operation to the provider-specific sub-driver
set +e
"${publish_release_script}" "${repository_name}" "${repository_ownername}" "${release_tag}" "${file_path}"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ]
then
	status "Error: ${publish_release_script} exited with error code ${exit_code}."
	exit 1
fi

exit 0
