#!/bin/sh
#: Name:        get_release_asset.sh
#: Purpose:     Downloads a public or private Bitbucket Downloads artifact via Bitbucket API v2.0 (pure curl).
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
_release_tag="${3}"
asset_name="${4}"
output_path="${5}"

if [ -z "${APPLICATION_REPOSITORY_TOKEN:-}" ]; then
	APPLICATION_REPOSITORY_TOKEN="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_TOKEN' 2>/dev/null || true)"
fi

P="https"; S="api"; D="bitbucket"; T="org"
API_BASE="${P}://${S}.${D}.${T}/2.0"
DL_URL="${API_BASE}/repositories/${repository_ownername}/${repository_name}/downloads/${asset_name}"

"${MKDIR:-mkdir}" -p "$(dirname "${output_path}")"

if [ -n "${APPLICATION_REPOSITORY_TOKEN:-}" ] && [ "${APPLICATION_REPOSITORY_TOKEN}" != "none" ]; then
	curl -fL --progress-bar \
		-H "Authorization: Bearer ${APPLICATION_REPOSITORY_TOKEN}" \
		-o "${output_path}" "${DL_URL}"
else
	curl -fL --progress-bar -o "${output_path}" "${DL_URL}"
fi

[ -s "${output_path}" ] || { status "Error: Downloaded Bitbucket asset is empty at ${output_path}"; exit 1; }
exit 0
