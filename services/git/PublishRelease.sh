#!/bin/sh
#: Name:        PublishRelease.sh
#: Purpose:     Orchestrates release asset publishing across configured Git providers.
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     1.0
#:
#: Usage:       PublishRelease.sh <repository_name> <release_tag> <file_path> [repository_provider] [repository_ownername]
#:              PublishRelease.sh [-h|--help]
set -e

if [ -r /home/buildhome.dat ]
then
	BUILD_HOME="$(cat /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

	if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi
else
	echo "Application root configuration file missing at /home/buildhome.dat" >&2
	exit 1
fi

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"

status()
{
	"${log_status_messages_script}" "${1}" 2>/dev/null >&2
}

if [ -z "${1:-}" ] || [ -z "${2:-}" ] || [ -z "${3:-}" ]
then
	status "Error: 3 arguments are required with 2 optional arguments."
	status "Usage: $0 <repository_name> <release_tag> <file_path> [repository_provider] [repository_ownername]"
	exit 1
fi

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

repository_name="${1}"
release_tag="${2}"
file_path="${3}"

# Default to APPLICATION_REPOSITORY_* (overridable via $4 and $5)
if [ -n "${4:-}" ]; then
	repository_provider="${4}"
else
	repository_provider="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_PROVIDER')"
fi

if [ -n "${5:-}" ]; then
	repository_ownername="${5}"
else
	repository_ownername="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_OWNER')"
fi

# Resolve APPLICATION_REPOSITORY_TOKEN from environment or build config, and exit if missing
if [ -z "${APPLICATION_REPOSITORY_TOKEN:-}" ]; then
	APPLICATION_REPOSITORY_TOKEN="$("${get_variable_value_script}" 'APPLICATION_REPOSITORY_TOKEN' 2>/dev/null || true)"
fi

if [ -z "${APPLICATION_REPOSITORY_TOKEN}" ]; then
	status "Error: APPLICATION_REPOSITORY_TOKEN is not set. Please set APPLICATION_REPOSITORY_TOKEN in your configuration file or environment."
	echo "Error: APPLICATION_REPOSITORY_TOKEN is not set. Please set APPLICATION_REPOSITORY_TOKEN in your configuration file or environment." >&2
	exit 1
fi

export APPLICATION_REPOSITORY_TOKEN
export GITHUB_TOKEN="${APPLICATION_REPOSITORY_TOKEN}"
export GITLAB_TOKEN="${APPLICATION_REPOSITORY_TOKEN}"
export BITBUCKET_TOKEN="${APPLICATION_REPOSITORY_TOKEN}"

if [ ! -r "${file_path}" ]
then
	status "Error: Release asset file not found or not readable at ${file_path}"
	exit 1
fi

publish_release_script="${BUILD_HOME}/services/git/${repository_provider}/PublishRelease.sh"

if [ ! -f "${publish_release_script}" ]
then
	status "Error: Git provider script not found at ${publish_release_script}"
	exit 1
fi

if [ ! -x "${publish_release_script}" ]
then
	status "Error: Git provider script at ${publish_release_script} is not executable."
	exit 1
fi

set +e
"${publish_release_script}" "${repository_name}" "${repository_ownername}" "${release_tag}" "${file_path}"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ]
then
	status "Error: ${publish_release_script} exited with error code ${exit_code}."
	exit 1
fi

exit 0



