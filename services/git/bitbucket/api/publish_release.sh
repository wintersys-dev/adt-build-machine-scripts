#!/bin/sh
#: Name:        publish_release.sh
#: Purpose:     Publishes a release asset (and .sha256 sidecar) to Bitbucket Downloads via REST API 2.0.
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
_release_tag="${3}"
file_path="${4}"

set +e
REPOSITORY_TOKEN="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_TOKEN' 2>/dev/null)"
set -e

if [ -z "${REPOSITORY_TOKEN}" ] || [ "${REPOSITORY_TOKEN}" = "none" ]
then
	if [ -t 0 ] || [ -r /dev/tty ]
	then
		"${PRINTF}" "Enter Bitbucket Repository Access Token (APPLICATION_REPOSITORY_TOKEN): " >/dev/tty
		stty -echo </dev/tty 2>/dev/null || true
		read -r REPOSITORY_TOKEN </dev/tty
		stty echo </dev/tty 2>/dev/null || true
		"${PRINTF}" "\n" >/dev/tty
	fi
fi

if [ -z "${REPOSITORY_TOKEN}" ] || [ "${REPOSITORY_TOKEN}" = "none" ]
then
	status "Error: APPLICATION_REPOSITORY_TOKEN is required to publish Bitbucket downloads."
	exit 1
fi

sha_file="${file_path}.sha256"
if [ ! -r "${sha_file}" ]
then
	sha256sum "${file_path}" > "${sha_file}"
fi

tmp_resp="$("${MKTEMP}" /tmp/bb_upload.XXXXXX.txt)"
cleanup() {
	unset REPOSITORY_TOKEN
	"${RM}" -f "${tmp_resp}"
}
trap cleanup EXIT INT TERM

PROTO="https://"
API_SUB="api"
DOM="bitbucket"
TLD="org"
downloads_endpoint="${PROTO}${API_SUB}.${DOM}.${TLD}/2.0/repositories/${repository_ownername}/${repository_name}/downloads"

upload_bitbucket_file() {
	asset_path="$1"
	asset_name="$(basename "${asset_path}")"

	set +e
	UPL_CODE=$("${PRINTF}" 'Authorization: Bearer %s\n' "${REPOSITORY_TOKEN}" | \
	"${CURL}" -s -X POST --connect-timeout 30 -H @- \
	-F "files=@${asset_path}" \
	-o "${tmp_resp}" \
	-w "%{http_code}" \
	"${downloads_endpoint}")
	set -e

	if [ "${UPL_CODE}" != "201" ] && [ "${UPL_CODE}" != "200" ]
	then
		err_msg="$("${CAT}" "${tmp_resp}" 2>/dev/null || true)"
		status "Error ${UPL_CODE}: Failed to upload '${asset_name}' to Bitbucket Downloads (${err_msg})"
		return 1
	fi

	"${PRINTF}" '%s%s.%s/%s/%s/downloads/%s\n' "${PROTO}" "${DOM}" "${TLD}" "${repository_ownername}" "${repository_name}" "${asset_name}"
}

download_url="$(upload_bitbucket_file "${file_path}")"
upload_bitbucket_file "${sha_file}" >/dev/null

"${PRINTF}" '%s\n' "${download_url}"
exit 0
