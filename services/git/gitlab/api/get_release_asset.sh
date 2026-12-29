#!/bin/sh
#: Name:        get_release_asset.sh
#: Purpose:     Downloads a public or private GitLab Release asset via GitLab REST API v4 (pure curl).
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     1.0
set -e

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"
log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
status() { "${log_status_messages_script}" "${1}" 2>/dev/null >&2; }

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
ENC_PROJ="$(printf '%s/%s' "${repository_ownername}" "${repository_name}" | sed 's|/|%2F|g')"

"${MKDIR:-mkdir}" -p "$(dirname "${output_path}")"

if [ -n "${APPLICATION_REPOSITORY_TOKEN:-}" ] && [ "${APPLICATION_REPOSITORY_TOKEN}" != "none" ]; then
	REL_JSON="$(curl -fsSL -H "PRIVATE-TOKEN: ${APPLICATION_REPOSITORY_TOKEN}" \
		"${API_BASE}/projects/${ENC_PROJ}/releases/${release_tag}")"

	ASSET_URL="$(printf '%s' "${REL_JSON}" \

		| jq -r --arg n "${asset_name}" '[.assets.links[] | select(.name == $n)][0].direct_asset_url // [.assets.links[] | select(.name == $n)][0].url // empty')"

	[ -n "${ASSET_URL}" ] && [ "${ASSET_URL}" != "null" ] \
		|| { status "Error: Asset '${asset_name}' not found in GitLab release '${release_tag}'"; exit 1; }

	curl -fL --progress-bar -H "PRIVATE-TOKEN: ${APPLICATION_REPOSITORY_TOKEN}" -o "${output_path}" "${ASSET_URL}"
else
	curl -fL --progress-bar -o "${output_path}" \
		"${WEB_BASE}/${repository_ownername}/${repository_name}/-/releases/${release_tag}/downloads/${asset_name}"
fi

[ -s "${output_path}" ] || { status "Error: Downloaded GitLab release asset is empty at ${output_path}"; exit 1; }
exit 0
