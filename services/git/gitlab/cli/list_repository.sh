#!/bin/sh
#: Name:        list_repository.sh
#: Purpose:     Checks a GitLab project state ("full", "empty", or "none") via Git CLI (public first, authenticated fallback).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       list_repository.sh <repository_name> <repository_ownername>
#:              list_repository.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] The name/slug of the GitLab project to inspect.
#:              $2         [Required] The GitLab username or group path (repository owner).
#:              Environment:
#:              BUILD_HOME       Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:              - External binaries: base64, cat, cut, echo, git, grep, printf
#:              Exit Codes:
#:              0          Project state ("full", "empty", or "none") printed to stdout
#:              1          Missing arguments, layout faults, or authentication encoding failure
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
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

# Route status log entries to stderr so stdout remains clean for callers
status()
{
	"${log_status_messages_script}" "${1}" 2>/dev/null >&2
}

if [ -z "${1}" ]
then
	status "Error: Repository name and repository ownername arguments are required."
	status "Usage: $0 <repository_name> <repository_ownername>"
	exit 1
fi

repository_name="${1}"
repository_ownername="${2}"

set +e
REPOSITORY_TOKEN="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_TOKEN')"
set -e

if [ -z "${REPOSITORY_TOKEN}" ]
then
	status "Error: Failed to fetch required context variables (APPLICATION_REPOSITORY_TOKEN)."
	exit 1
fi

encoded_auth="$(${PRINTF} '%s' "oauth2:${REPOSITORY_TOKEN}" | "${BASE64}" -w0)"
unset REPOSITORY_TOKEN

if [ -z "${encoded_auth}" ]
then
	status "Error: Failed to encode GitLab authentication header."
	exit 1
fi

export GIT_CONFIG_COUNT=1
export GIT_CONFIG_KEY_0="http.extraheader"
export GIT_CONFIG_VALUE_0="Authorization: Basic ${encoded_auth}"
export GIT_TERMINAL_PROMPT=0

set +e
ls_output="$(${GIT} ls-remote "https://gitlab.com/${repository_ownername}/${repository_name}.git" 2>/dev/null)"
git_status="$?"
set -e

unset GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0 GIT_TERMINAL_PROMPT encoded_auth

if [ "${git_status}" -ne 0 ]
then
	"${ECHO}" "none"
	exit 0
fi

if "${ECHO}" "${ls_output}" | "${GREP}" -q 'HEAD'
then
	"${ECHO}" "full"
else
	"${ECHO}" "empty"
fi

exit 0
