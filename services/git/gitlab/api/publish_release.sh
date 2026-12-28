#!/bin/sh
#: Name:        publish_release.sh
#: Purpose:     Publishes a release asset (and .sha256 sidecar) to GitLab Releases via REST API v4.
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
		"${PRINTF}" "Enter GitLab Repository Token (APPLICATION_REPOSITORY_TOKEN): " >/dev/tty
		stty -echo </dev/tty 2>/dev/null || true
		read -r REPOSITORY_TOKEN </dev/tty
		stty echo </dev/tty 2>/dev/null || true
		"${PRINTF}" "\n" >/dev/tty
	fi
fi

if [ -z "${REPOSITORY_TOKEN}" ] || [ "${REPOSITORY_TOKEN}" = "none" ]
then
	status "Error: APPLICATION_REPOSITORY_TOKEN is required to publish GitLab releases."
	exit 1
fi

sha_file="${file_path}.sha256"
if [ ! -r "${sha_file}" ]
then
	sha256sum "${file_path}" > "${sha_file}"
fi

tmp_json="$("${MKTEMP}" /tmp/gl_release.XXXXXX.json)"
cleanup() {
	unset REPOSITORY_TOKEN
	"${RM}" -f "${tmp_json}"
}
trap cleanup EXIT INT TERM

PROTO="https://"
DOM="gitlab"
TLD="com"
encoded_project="$("${PRINTF}" '%s/%s' "${repository_ownername}" "${repository_name}" | "${JQ}" -sRr @uri)"
api_base="${PROTO}${DOM}.${TLD}/api/v4/projects/${encoded_project}"
pkg_version="${release_tag#v}"

upload_gitlab_package() {
	asset_path="$1"
	asset_name="$(basename "${asset_path}")"
	pkg_url="${api_base}/packages/generic/wintersys-snapshots/${pkg_version}/${asset_name}"

	set +e
	UPL_CODE=$("${PRINTF}" 'PRIVATE-TOKEN: %s\n' "${REPOSITORY_TOKEN}" | \
	"${CURL}" -s -X PUT --connect-timeout 30 -H @- \
	--upload-file "${asset_path}" \
	-o "${tmp_json}" \
	-w "%{http_code}" \
	"${pkg_url}")
	set -e

	if [ "${UPL_CODE}" != "201" ] && [ "${UPL_CODE}" != "200" ]
	then
		err_msg="$("${JQ}" -r '.message // empty' "${tmp_json}" 2>/dev/null || true)"
		status "Error ${UPL_CODE}: Failed to upload '${asset_name}' to GitLab Generic Packages (${err_msg})"
		return 1
	fi

	"${PRINTF}" '%s\n' "${pkg_url}"
}

download_url="$(upload_gitlab_package "${file_path}")"
sha_url="$(upload_gitlab_package "${sha_file}")"

# Ensure release exists for release_tag
set +e
REL_CODE=$("${PRINTF}" 'PRIVATE-TOKEN: %s\n' "${REPOSITORY_TOKEN}" | \
"${CURL}" -s --connect-timeout 15 -H @- \
-o "${tmp_json}" \
-w "%{http_code}" \
"${api_base}/releases/${release_tag}")
set -e

if [ "${REL_CODE}" != "200" ]
then
	rel_payload="$("${JQ}" -n --arg tag "${release_tag}" --arg name "Wintersys ADT Snapshot (${release_tag})" \
		'{tag_name: $tag, name: $name, description: "Provider-agnostic Wintersys ADT golden image."}')"

	: > "${tmp_json}"
	set +e
	REL_CODE=$("${PRINTF}" 'PRIVATE-TOKEN: %s\n' "${REPOSITORY_TOKEN}" | \
	"${CURL}" -s -X POST --connect-timeout 15 -H @- \
	-H "Content-Type: application/json" \
	-d "${rel_payload}" \
	-o "${tmp_json}" \
	-w "%{http_code}" \
	"${api_base}/releases")
	set -e

	if [ "${REL_CODE}" != "201" ]
	then
		err_msg="$("${JQ}" -r '.message // empty' "${tmp_json}" 2>/dev/null || true)"
		status "Error ${REL_CODE}: Failed to create GitLab release '${release_tag}' (${err_msg})"
		exit 1
	fi
fi

# Link both Generic Package URLs as Release Assets
for pair in "$(basename "${file_path}")|${download_url}" "$(basename "${sha_file}")|${sha_url}"; do
	l_name="${pair%%|*}"
	l_url="${pair#*|}"
	link_payload="$("${JQ}" -n --arg n "${l_name}" --arg u "${l_url}" '{name: $n, url: $u, link_type: "image"}')"
	"${PRINTF}" 'PRIVATE-TOKEN: %s\n' "${REPOSITORY_TOKEN}" | \
	"${CURL}" -s -X POST --connect-timeout 15 -H @- \
	-H "Content-Type: application/json" \
	-d "${link_payload}" \
	"${api_base}/releases/${release_tag}/assets/links" >/dev/null 2>&1 || true
done

"${PRINTF}" '%s\n' "${download_url}"
exit 0
