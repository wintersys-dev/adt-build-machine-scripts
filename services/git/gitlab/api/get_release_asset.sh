#!/bin/sh
#: Name:        get_release_asset.sh
#: Purpose:     Downloads a public or private GitLab Release asset via GitLab REST API v4 (pure curl).
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     1.2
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

P="https"; D="gitlab"; T="com"
API_BASE="${P}://${D}.${T}/api/v4"
WEB_BASE="${P}://${D}.${T}"
ENC_PROJ="$("${PRINTF:-printf}" '%s/%s' "${repository_ownername}" "${repository_name}" | "${SED:-sed}" 's|/|%2F|g')"

"${MKDIR:-mkdir}" -p "$(dirname "${output_path}")"

if [ -n "${APPLICATION_REPOSITORY_TOKEN:-}" ] && [ "${APPLICATION_REPOSITORY_TOKEN}" != "none" ]; then
	REL_URL="${API_BASE}/projects/${ENC_PROJ}/releases/${release_tag}"
	RAW_REL="$(curl -sS -w '\n%{http_code}' \
		-H "PRIVATE-TOKEN: ${APPLICATION_REPOSITORY_TOKEN}" \
		"${REL_URL}")"
	REL_CODE="$("${PRINTF:-printf}" '%s' "${RAW_REL}" | tail -n 1)"
	RELEASE_JSON="$("${PRINTF:-printf}" '%s' "${RAW_REL}" | sed '$d')"

	if [ "${REL_CODE}" -lt 200 ] || [ "${REL_CODE}" -ge 300 ]; then
		"${PRINTF:-printf}" "ERROR: GitLab API GET %s failed (HTTP %s): %s\n" "${REL_URL}" "${REL_CODE}" "${RELEASE_JSON}" >&2
		status "Error: GitLab API GET ${REL_URL} failed (HTTP ${REL_CODE})."
		exit 1
	fi

	ASSET_URL="$("${PRINTF:-printf}" '%s' "${RELEASE_JSON}" \

		| jq -r --arg n "${asset_name}" '[.assets.links[] | select(.name == $n)][0].direct_asset_url // [.assets.links[] | select(.name == $n)][0].url // empty')"

	if [ -z "${ASSET_URL}" ] || [ "${ASSET_URL}" = "null" ]; then
		status "Error: Asset '${asset_name}' not found in GitLab release '${release_tag}' (${repository_ownername}/${repository_name})."
		exit 1
	fi

	# Check whether GitLab redirects to external object storage (S3/GCS) or serves directly
	RAW_HEAD="$(curl -sS -o /dev/null -w '%{http_code}\n%{redirect_url}' \
		-H "PRIVATE-TOKEN: ${APPLICATION_REPOSITORY_TOKEN}" \
		"${ASSET_URL}")"
	HEAD_CODE="$("${PRINTF:-printf}" '%s' "${RAW_HEAD}" | head -n 1)"
	SIGNED_URL="$("${PRINTF:-printf}" '%s' "${RAW_HEAD}" | tail -n 1)"

	if [ "${HEAD_CODE}" -ge 300 ] && [ "${HEAD_CODE}" -lt 400 ] && [ -n "${SIGNED_URL}" ]; then
		curl -fL --progress-bar -o "${output_path}" "${SIGNED_URL}"
	elif [ "${HEAD_CODE}" -ge 200 ] && [ "${HEAD_CODE}" -lt 300 ]; then
		curl -fL --progress-bar \
			-H "PRIVATE-TOKEN: ${APPLICATION_REPOSITORY_TOKEN}" \
			-o "${output_path}" "${ASSET_URL}"
	else
		"${PRINTF:-printf}" "ERROR: GitLab asset GET %s failed (HTTP %s).\n" "${ASSET_URL}" "${HEAD_CODE}" >&2
		status "Error: GitLab asset GET ${ASSET_URL} failed (HTTP ${HEAD_CODE})."
		exit 1
	fi
else
	PUB_URL="${WEB_BASE}/${repository_ownername}/${repository_name}/-/releases/${release_tag}/downloads/${asset_name}"
	PUB_CODE="$(curl -sS -fL --progress-bar -w '%{http_code}' -o "${output_path}" "${PUB_URL}" || true)"
	if [ "${PUB_CODE}" != "200" ]; then
		"${PRINTF:-printf}" "ERROR: Public GitLab download GET %s failed (HTTP %s). If private, set APPLICATION_REPOSITORY_TOKEN.\n" "${PUB_URL}" "${PUB_CODE}" >&2
		exit 1
	fi
fi

[ -s "${output_path}" ] || { status "Error: Downloaded GitLab release asset is missing or empty at ${output_path}"; exit 1; }
exit 0

