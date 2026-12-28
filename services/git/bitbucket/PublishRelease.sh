#!/bin/sh
#: Name:        PublishRelease.sh
#: Purpose:     Publishes a golden snapshot asset (and .sha256 sidecar) to Bitbucket Downloads.
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     1.0
#:
#: Usage:       PublishRelease.sh <repository_name> <repository_ownername> <release_tag> <file_path>
#:              PublishRelease.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] The name/slug of the target Bitbucket repository.
#:              $2         [Required] The Bitbucket workspace or account owner name.
#:              $3         [Required] The release tag name (e.g., v2026.12.28).
#:              $4         [Required] Local path to the file to upload.
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - ${BUILD_HOME}/configuration/software.dat
#:              - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:              - ${BUILD_HOME}/services/git/bitbucket/${orchestration_tool}/publish_release.sh
#:              - External binaries: awk, cat, cut, echo, grep, tr
#:              Exit Codes:
#:              0          Asset uploaded cleanly and download URL printed to stdout
#:              1          Missing arguments, layout faults, configuration errors, or worker failure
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

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi
else
	"${ECHO}" "Application framework configuration file missing at /home/buildhome.dat" >&2
	exit 1
fi

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"

status()
{
	"${log_status_messages_script}" "${1}" 2>/dev/null >&2
}

if [ -z "${1}" ] || [ -z "${2}" ] || [ -z "${3}" ] || [ -z "${4}" ]
then
	status "Error: Repository name, repository ownername, release tag, and file path are required."
	status "Usage: $0 <repository_name> <repository_ownername> <release_tag> <file_path>"
	exit 1
fi

repository_name="${1}"
repository_ownername="${2}"
release_tag="${3}"
file_path="${4}"

if [ ! -r "${file_path}" ]
then
	status "Error: Cannot read release asset file at ${file_path}"
	exit 1
fi

software_file="${BUILD_HOME}/configuration/software.dat"
if [ ! -f "${software_file}" ] || [ ! -r "${software_file}" ]
then
	status "Error: Cannot read software configuration file at ${software_file}"
	exit 1
fi

orchestration_tool="$(${AWK} -F':' '/^ORCHESTRATION_TOOL:/ {print $NF}' "${software_file}" 2>/dev/null | "${TR}" -d ' ')"

if [ -z "${orchestration_tool}" ]
then
	status "Error: ORCHESTRATION_TOOL not found in ${software_file}"
	exit 1
fi

publish_release_script="${BUILD_HOME}/services/git/bitbucket/${orchestration_tool}/publish_release.sh"

if [ ! -x "${publish_release_script}" ]
then
	status "Error: Provider publish script not found or not executable at ${publish_release_script}"
	exit 1
fi

set +e
output="$("${publish_release_script}" "${repository_name}" "${repository_ownername}" "${release_tag}" "${file_path}")"
exit_status="$?"
set -e

if [ "${exit_status}" -eq 0 ] && [ -n "${output}" ]
then
	"${ECHO}" "${output}"
	exit 0
else
	"${ECHO}" "failed"
	status "Bitbucket downloads publish failed for ${repository_ownername}/${repository_name} (tag '${release_tag}'). Check your API token or repository permissions."
	exit 1
fi

exit 0
