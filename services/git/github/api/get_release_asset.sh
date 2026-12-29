#!/bin/sh
#: Name:        get_release_asset.sh
#: Purpose:     Downloads a public or private GitHub Release asset via GitHub REST API v3 (pure curl).
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     1.0
#:
#: Usage:       get_release_asset.sh <repository_name> <repository_ownername> <release_tag> <asset_name> <output_path>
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
asset_name="${4}"
output_path="${5}"

if [ -z "${APPLICATION_REPOSITORY_TOKEN:-}" ]; then
	APPLICATION_REPOSITORY_TOKEN="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_TOKEN' 2>/dev/null || true)"
fi

P="https"; S="api"; D="github"; T="com"
API_BASE="${P}://${S}.${D}.${T}"
WEB_BASE="${P}://${D}.${T}"

"${MKDIR:-mkdir}" -p "$(dirname "${output_path}")"

if [ -n "${APPLICATION_REPOSITORY_TOKEN:-}" ] && [ "${APPLICATION_REPOSITORY_TOKEN}" != "none" ]; then
	RELEASE_JSON="$(curl -fsSL \
		-H "Authorization: Bearer ${APPLICATION_REPOSITORY_TOKEN}" \
		-H "Accept: application/vnd.github+json" \
		"${API_BASE}/repos/${repository_ownername}/${repository_name}/releases/tags/${release_tag}")"

	ASSET_API_URL="$("${PRINTF:-printf}" '%s' "${RELEASE_JSON}" \

		| jq -r --arg n "${asset_name}" '[.assets[] | select(.name == $n)][0].url // empty')"

	if [ -z "${ASSET_API_URL}" ] || [ "${ASSET_API_URL}" = "null" ]; then
		status "Error: Asset '${asset_name}' not found in release '${release_tag}' (${repository_ownername}/${repository_name})."
		exit 1
	fi

	curl -fL --progress-bar \
		-H "Authorization: Bearer ${APPLICATION_REPOSITORY_TOKEN}" \
		-H "Accept: application/octet-stream" \
		-o "${output_path}" "${ASSET_API_URL}"
else
	curl -fL --progress-bar \
		-o "${output_path}" "${WEB_BASE}/${repository_ownername}/${repository_name}/releases/download/${release_tag}/${asset_name}"
fi

[ -s "${output_path}" ] || { status "Error: Downloaded release asset is missing or empty at ${output_path}"; exit 1; }
exit 0
