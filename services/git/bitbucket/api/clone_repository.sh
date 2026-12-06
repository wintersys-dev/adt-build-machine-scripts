#!/bin/sh
#: Name:        clone_repository.sh
#: Purpose:     Downloads and extracts a Bitbucket repository branch archive (public first, authenticated fallback).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       clone_repository.sh <repository_name> <branch> <destination_directory> <repository_ownername>
#:              clone_repository.sh [-h|--help]
#:              Parameters:
#:              $1         [Required] The name/slug of the repository to download.
#:              $2         [Required] Target branch name.
#:              $3         [Required] Local destination directory for the extracted files.
#:              $4         [Required] The Bitbucket workspace or repository owner name.
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:              - External binaries: cat, curl, cut, echo, grep, gzip, head, mkdir, mktemp, printf, rm, tar
#:              Exit Codes:
#:              0          Repository archive downloaded and extracted cleanly
#:              1          Missing arguments, layout faults, extraction error, or unexpected HTTP code
#:              400        Bad Request (invalid branch or repository parameter syntax)
#:              401        Unauthorized (invalid or expired APPLICATION_REPOSITORY_TOKEN or email)
#:              403        Forbidden (token lacks read permissions for target repository)
#:              404        Not Found (repository or branch does not exist)
#:              429        Rate Limit Exceeded
#:              500        Bitbucket Gateway or Remote Server Exception (5xx)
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
	status "Error: Repository name, branch, destination directory and repository owner  are required."
	status "Usage: $0 <repository_name> <branch> <destination_directory> <repository_ownername> "
	exit 1
fi

repository_name="${1}"
branch="${2}"
destination_directory="${3}"
repository_ownername="${4}"

tmp_archive="$(${MKTEMP} /tmp/repo_archive.XXXXXX.tar.gz)"

cleanup() {
	"${RM}" -f "${tmp_archive}"
}
trap cleanup EXIT INT TERM

# If branch contains a '/', resolve it to its commit hash first (Bitbucket /get/ fails on slashes)
target_ref="${branch}"
case "${branch}" in
	*/*)
		branch_api="https://api.bitbucket.org/2.0/repositories/${repository_ownername}/${repository_name}/refs/branches/${branch}"
		set +e
		REPOSITORY_TOKEN="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_TOKEN')"
		ATLASSIAN_EMAIL="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_EMAIL')"
		set -e

		if [ -n "${REPOSITORY_TOKEN}" ] && [ "${REPOSITORY_TOKEN}" != "none" ] && [ -n "${ATLASSIAN_EMAIL}" ] && [ "${ATLASSIAN_EMAIL}" != "none" ]
		then
		branch_json=$("${PRINTF}" 'user = "%s:%s"\n' "${ATLASSIAN_EMAIL}" "${REPOSITORY_TOKEN}" | "${CURL}" -s -L --connect-timeout 15 -K - "${branch_api}")
		elif [ -n "${REPOSITORY_TOKEN}" ] && [ "${REPOSITORY_TOKEN}" != "none" ]
		then
		branch_json=$("${PRINTF}" 'Authorization: Bearer %s\n' "${REPOSITORY_TOKEN}" | "${CURL}" -s -L --connect-timeout 15 -H @- "${branch_api}")
		else
		branch_json=$("${CURL}" -s -L --connect-timeout 15 "${branch_api}")
		fi
		unset REPOSITORY_TOKEN ATLASSIAN_EMAIL

	target_ref=$("${ECHO}" "${branch_json}" | "${GREP}" -o '"hash"[[:space:]]*:[[:space:]]*"[0-9a-f]\{40\}"' | "${HEAD}" -n 1 | "${CUT}" -d'"' -f4)
		if [ -z "${target_ref}" ]
		then
			status "Error 404: Not Found. Could not resolve branch '${branch}' on Bitbucket." >&2
			exit 1
		fi
		archive_url="https://bitbucket.org/${repository_ownername}/${repository_name}/get/${target_ref}.tar.gz"

		;;
	*)
		archive_url="https://bitbucket.org/${repository_ownername}/${repository_name}/get/${branch}.tar.gz"
		;;
esac

# 1. Attempt unauthenticated download first (works for public repositories)
set +e
HTTP_CODE=$("${CURL}" -s -L --connect-timeout 15 \
-o "${tmp_archive}" \
-w "%{http_code}" \
"${archive_url}")
set -e

# Verify that HTTP 200 actually returned a gzip archive (Bitbucket can return 200 HTML login pages)
is_valid_gzip=0
if [ "${HTTP_CODE}" = "200" ] && "${GZIP}" -t "${tmp_archive}" 2>/dev/null
then
	is_valid_gzip=1
fi

# 2. If public access failed or did not return a valid gzip archive, retry with Bitbucket credentials
if [ "${is_valid_gzip}" -ne 1 ]
then
	set +e
	REPOSITORY_TOKEN="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_TOKEN' 2>/dev/null)"
	ATLASSIAN_EMAIL="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_EMAIL' 2>/dev/null)"
	set -e

	if [ -n "${REPOSITORY_TOKEN}" ] && [ "${REPOSITORY_TOKEN}" != "none" ]
	then
		"${RM}" -f "${tmp_archive}"

		if [ -n "${ATLASSIAN_EMAIL}" ] && [ "${ATLASSIAN_EMAIL}" != "none" ]
		then
			# Atlassian Account API Token (email:token Basic Auth)
			set +e
			HTTP_CODE=$("${PRINTF}" 'user = "%s:%s"\n' "${ATLASSIAN_EMAIL}" "${REPOSITORY_TOKEN}" | \
			"${CURL}" -s -L --connect-timeout 15 -K - \
			-o "${tmp_archive}" \
			-w "%{http_code}" \
			"${archive_url}")
			set -e
		else
			# Bitbucket Repository / Workspace Access Token (Bearer Auth)
			set +e
			HTTP_CODE=$("${PRINTF}" 'Authorization: Bearer %s\n' "${REPOSITORY_TOKEN}" | \
			"${CURL}" -s -L --connect-timeout 15 -H @- \
			-o "${tmp_archive}" \
			-w "%{http_code}" \
			"${archive_url}")
			set -e
		fi
	fi

	unset REPOSITORY_TOKEN ATLASSIAN_EMAIL
fi

case "${HTTP_CODE}" in
	000)
		status "Error 000: Connection failed or timed out while reaching bitbucket.org."
		exit 1
		;;
	200)
		if ! "${GZIP}" -t "${tmp_archive}" 2>/dev/null
		then
			status "Error: Downloaded response from Bitbucket is not a valid gzip archive (check token scopes or branch name)."
			exit 1
		fi

		"${MKDIR}" -p "${destination_directory}"
		set +e
		"${TAR}" -xzf "${tmp_archive}" -C "${destination_directory}" --strip-components=1 >&2
		tar_status="$?"
		set -e

		if [ "${tar_status}" -ne 0 ]
		then
			status "Error: Failed to extract repository archive into ${destination_directory}."
			exit 1
		fi

		"${ECHO}" "${destination_directory}"
		exit 0
		;;
	400)
		status "Error 400: Bad Request. Check branch or repository parameter syntax."
		exit 1
		;;
	401)
		status "Error 401: Unauthorized. Your APPLICATION_REPOSITORY_TOKEN or APPLICATION_REPOSITORY_EMAIL is invalid or has expired."
		exit 1
		;;
	403)
		status "Error 403: Forbidden. Token lacks read permissions for ${repository_ownername}/${repository_name}."
		exit 1
		;;
	404)
		status "Error 404: Not Found. Repository ${repository_ownername}/${repository_name} or branch '${branch}' does not exist."
		exit 1
		;;
	429)
		status "Error 429: Rate Limit Exceeded. Back off request frequency."
		exit 1
		;;
	5*)
		status "Error ${HTTP_CODE}: Bitbucket Gateway or Remote Server Exception."
		exit 1
		;;
	*)
		status "Error ${HTTP_CODE}: Remote endpoint refused connection or threw an unexpected code."
		exit 1
		;;
esac
