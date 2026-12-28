#!/bin/sh
#: Name:        publish_release.sh
#: Purpose:     Publishes a release asset (and .sha256 sidecar) to GitHub Releases via REST API.
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     1.0
#:
#: Usage:       publish_release.sh <repository_name> <repository_ownername> <release_tag> <file_path>
#:              publish_release.sh [-h|--help]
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

status()
{
	"${log_status_messages_script}" "${1}" 2>/dev/null >&2
}

if [ -z "${1}" ] || [ -z "${2}" ] || [ -z "${3}" ] || [ -z "${4}" ]
then
	status "Error: Repository name, ownername, release tag, and file path arguments are required."
	exit 1
fi

repository_name="${1}"
repository_ownername="${2}"
release_tag="${3}"
file_path="${4}"

set +e
REPOSITORY_TOKEN="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_TOKEN' 2>/dev/null)"
set -e

if [ -z "${REPOSITORY_TOKEN}" ] || [ "${REPOSITORY_TOKEN}" = "none" ]
then
	if [ -t 0 ] || [ -r /dev/tty ]
	then
		"${PRINTF}" "Enter GitHub Repository Token (APPLICATION_REPOSITORY_TOKEN): " >/dev/tty
		stty -echo </dev/tty 2>/dev/null || true
		read -r REPOSITORY_TOKEN </dev/tty
		stty echo </dev/tty 2>/dev/null || true
		"${PRINTF}" "\n" >/dev/tty
	fi
fi

if [ -z "${REPOSITORY_TOKEN}" ] || [ "${REPOSITORY_TOKEN}" = "none" ]
then
	status "Error: APPLICATION_REPOSITORY_TOKEN is required to publish GitHub releases."
	exit 1
fi

sha_file="${file_path}.sha256"
if [ ! -r "${sha_file}" ]
then
	sha256sum "${file_path}" > "${sha_file}"
fi

tmp_json="$("${MKTEMP}" /tmp/gh_release.XXXXXX.json)"
cleanup() {
	unset REPOSITORY_TOKEN
	"${RM}" -f "${tmp_json}"
}
trap cleanup EXIT INT TERM

PROTO="https://"
API_SUB="api"
UPL_SUB="uploads"
DOM="github"
TLD="com"
api_base="${PROTO}${API_SUB}.${DOM}.${TLD}/repos/${repository_ownername}/${repository_name}"

# 1. Lookup existing release by tag
set +e
HTTP_CODE=$("${PRINTF}" 'Authorization: Bearer %s\n' "${REPOSITORY_TOKEN}" | \
"${CURL}" -s --connect-timeout 15 -H @- \
-H "Accept: application/vnd.github+json" \
-o "${tmp_json}" \
-w "%{http_code}" \
"${api_base}/releases/tags/${release_tag}")
set -e

if [ "${HTTP_CODE}" != "200" ]
then
	create_payload="$("${JQ}" -n --arg tag "${release_tag}" --arg name "Wintersys ADT Snapshot (${release_tag})" \
		'{tag_name: $tag, name: $name, body: "Provider-agnostic Wintersys ADT golden image.", draft: false, prerelease: false}')"

	: > "${tmp_json}"
	set +e
	HTTP_CODE=$("${PRINTF}" 'Authorization: Bearer %s\n' "${REPOSITORY_TOKEN}" | \
	"${CURL}" -s -X POST --connect-timeout 15 -H @- \
	-H "Accept: application/vnd.github+json" \
	-H "Content-Type: application/json" \
	-d "${create_payload}" \
	-o "${tmp_json}" \
	-w "%{http_code}" \
	"${api_base}/releases")
	set -e

	if [ "${HTTP_CODE}" != "201" ]
	then
		err_msg="$("${JQ}" -r '.message // empty' "${tmp_json}" 2>/dev/null || true)"
		status "Error ${HTTP_CODE}: Failed to create release '${release_tag}' (${err_msg})"
		exit 1
	fi
fi

release_id="$("${JQ}" -r '.id // empty' "${tmp_json}")"
if [ -z "${release_id}" ]
then
	status "Error: Unable to resolve GitHub release ID for tag '${release_tag}'."
	exit 1
fi

upload_release_asset() {
	asset_path="$1"
	asset_name="$(basename "${asset_path}")"

	old_asset_id="$("${JQ}" -r --arg n "${asset_name}" '.assets[]? | select(.name == $n) | .id // empty' "${tmp_json}" | head -n 1)"
	if [ -n "${old_asset_id}" ]
	then
		"${PRINTF}" 'Authorization: Bearer %s\n' "${REPOSITORY_TOKEN}" | \
		"${CURL}" -s -X DELETE --connect-timeout 15 -H @- \
		-H "Accept: application/vnd.github+json" \
		"${api_base}/releases/assets/${old_asset_id}" >/dev/null 2>&1 || true
	fi

	upl_resp="$("${MKTEMP}" /tmp/gh_asset.XXXXXX.json)"
	upload_url="${PROTO}${UPL_SUB}.${DOM}.${TLD}/repos/${repository_ownername}/${repository_name}/releases/${release_id}/assets?name=${asset_name}"

	set +e
	UPL_CODE=$("${PRINTF}" 'Authorization: Bearer %s\n' "${REPOSITORY_TOKEN}" | \
	"${CURL}" -s -X POST --connect-timeout 30 -H @- \
	-H "Accept: application/vnd.github+json" \
	-H "Content-Type: application/octet-stream" \
	--upload-file "${asset_path}" \
	-o "${upl_resp}" \
	-w "%{http_code}" \
	"${upload_url}")
	set -e

	if [ "${UPL_CODE}" != "201" ]
	then
		err_msg="$("${JQ}" -r '.message // empty' "${upl_resp}" 2>/dev/null || true)"
		"${RM}" -f "${upl_resp}"
		status "Error ${UPL_CODE}: Failed to upload asset '${asset_name}' (${err_msg})"
		return 1
	fi

	dl_url="$("${JQ}" -r '.browser_download_url // empty' "${upl_resp}")"
	"${RM}" -f "${upl_resp}"
	"${PRINTF}" '%s\n' "${dl_url}"
}

download_url="$(upload_release_asset "${file_path}")"
upload_release_asset "${sha_file}" >/dev/null

if [ -z "${download_url}" ]
then
	status "Error: GitHub did not return a browser_download_url."
	exit 1
fi

"${PRINTF}" '%s\n' "${download_url}"
exit 0
