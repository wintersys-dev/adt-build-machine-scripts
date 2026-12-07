#!/bin/sh
#: Name:        CloneRepository.sh
#: Purpose:     Clones or downloads a remote Git repository branch to a local path.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       CloneRepository.sh <repository_name> <branch> <destination_directory> <repository_ownername>
#:              Parameters:
#:              $1         [Required] The name/slug of the repository to clone.
#:              $2         [Required] The target branch name to clone.
#:              $3         [Required] The local destination directory path.
#:              $4         [Required] The Github workspace or repository owner name.
#:              Environment:
#:              BUILD_HOME       Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - ${BUILD_HOME}/configuration/software.dat
#:              - ${BUILD_HOME}/services/git/github/${orchestration_tool}/clone_repository.sh
#:              - External binaries: cat, echo, awk, tr, ls
#:              Exit Codes:
#:              0          Repository cloned cleanly and destination directory populated
#:              1          Missing arguments, layout faults, configuration errors, or clone failure
#:              CloneRepository.sh [-h|--help]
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
	"${ECHO}" "Application framework configuration file missing at /home/buildhome.dat"
	exit 1
fi

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"

# Route status log entries to the centralized logging utility
status()
{
	"${log_status_messages_script}" "${1}" 2>/dev/null
}

# Input validation
if [ -z "${1}" ] || [ -z "${2}" ] || [ -z "${3}" ] || [ -z "${4}" ]
then
	status "Error: Missing required arguments."
	status "Usage: $0 <repository_name> <branch> <destination_directory> <repository_ownername>"
	exit 1
fi

repository_name="${1}"
repository_branch="${2}"
destination_directory="${3}"
repository_ownername="${4}"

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

clone_repository_script="${BUILD_HOME}/services/git/github/${orchestration_tool}/clone_repository.sh"

worker_script="${clone_repository_script}"

if [ ! -x "${worker_script}" ]
then
	status "Error: Provider clone script not found or not executable at ${worker_script}"
	exit 1
fi

# Temporary disable set -e to evaluate git transaction failures manually
set +e
output="$(${worker_script} "${repository_name}"  "${repository_branch}" "${destination_directory}" "${repository_ownername}")"
clone_status="$?"
set -e

if [ "${clone_status}" -eq 0 ] && [ -d "${destination_directory}" ] && [ -n "$(${LS} -A "${destination_directory}")" ]
then
	"${ECHO}" "${output}"
else
	"${ECHO}" "failed"
	status "Git clone failed for ${repository_ownername}/${repository_name}. Check your API token, branch, or repository URL."
	exit 1
fi

exit 0
