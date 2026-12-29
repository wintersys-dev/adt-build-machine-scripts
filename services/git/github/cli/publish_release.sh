#!/bin/sh
#: Name:        publish_release.sh
#: Purpose:     Delegates GitHub Release publishing directly to the REST API worker (zero gh CLI dependency).
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     1.2
#:
#: Usage:       publish_release.sh <repository_name> <repository_ownername> <release_tag> <file_path>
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

status()
{
	"${log_status_messages_script}" "${1}" 2>/dev/null >&2
}

if [ -z "${1:-}" ] || [ -z "${2:-}" ] || [ -z "${3:-}" ] || [ -z "${4:-}" ]
then
	status "Error: Repository name, repository ownername, release tag, and file path are required."
	exit 1
fi

api_publish_script="${BUILD_HOME}/services/git/github/api/publish_release.sh"

if [ ! -x "${api_publish_script}" ]
then
	status "Error: Executable REST API publish script not found at ${api_publish_script}"
	exit 1
fi

exec "${api_publish_script}" "${1}" "${2}" "${3}" "${4}"

