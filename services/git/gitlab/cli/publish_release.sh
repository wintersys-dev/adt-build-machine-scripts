#!/bin/sh
#: Name:        publish_release.sh
#: Purpose:     Publishes a release asset (and .sha256 sidecar) to GitLab Releases via GitLab CLI (glab).
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     1.0
#:
#: Usage:       publish_release.sh <repository_name> <repository_ownername> <release_tag> <file_path>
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
else
	"${ECHO}" "Application framework configuration file missing at /home/buildhome.dat" >&2
	exit 1
fi

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

status()
{
	"${log_status_messages_script}" "${1}" 2>/dev/null >&2
}

repository_name="${1}"
repository_ownername="${2}"
release_tag="${3}"
file_path="${4}"

set +e
REPOSITORY_TOKEN="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_TOKEN' 2>/dev/null)"
set -e

if [ -n "${REPOSITORY_TOKEN}" ] && [ "${REPOSITORY_TOKEN}" != "none" ]
then
	export GITLAB_TOKEN="${REPOSITORY_TOKEN}"
fi
unset REPOSITORY_TOKEN

sha_file="${file_path}.sha256"
[ -r "${sha_file}" ] || sha256sum "${file_path}" > "${sha_file}"

repo_slug="${repository_ownername}/${repository_name}"

if ! glab release view "${release_tag}" --repo "${repo_slug}" >/dev/null 2>&1
then
	glab release create "${release_tag}" --repo "${repo_slug}" \
		--name "Wintersys ADT Snapshot (${release_tag})" \
		--notes "Provider-agnostic Wintersys ADT golden image." >/dev/null
fi

glab release upload "${release_tag}" "${file_path}" "${sha_file}" --repo "${repo_slug}" >/dev/null
unset GITLAB_TOKEN

PROTO="https://"
DOM="gitlab"
TLD="com"
asset_name="$(basename "${file_path}")"
"${PRINTF}" '%s%s.%s/%s/-/releases/%s/downloads/%s\n' "${PROTO}" "${DOM}" "${TLD}" "${repo_slug}" "${release_tag}" "${asset_name}"
exit 0
