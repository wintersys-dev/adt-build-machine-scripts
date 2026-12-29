#!/bin/sh
#: Name:        GetReleaseAsset.sh
#: Purpose:     Routes GitLab release asset downloads to the configured orchestration worker.
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     1.0
#:
#: Usage:       GetReleaseAsset.sh <repository_name> <repository_ownername> <release_tag> <asset_name> <output_path>
set -e

if [ -r /home/buildhome.dat ]; then
	BUILD_HOME="$(cat /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"
else
	"${ECHO}" "Application framework configuration file missing at /home/buildhome.dat" >&2
	exit 1
fi

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
status() { "${log_status_messages_script}" "${1}" 2>/dev/null >&2; }

[ -n "${1:-}" ] && [ -n "${2:-}" ] && [ -n "${3:-}" ] && [ -n "${4:-}" ] && [ -n "${5:-}" ] \
	|| { status "Error: Repository name, owner, release tag, asset name, and output path are required."; exit 1; }

software_file="${BUILD_HOME}/configuration/software.dat"
orchestration_tool="$(${AWK} -F':' '/^ORCHESTRATION_TOOL:/ {print $NF}' "${software_file}" 2>/dev/null | "${TR}" -d ' ')"
[ -n "${orchestration_tool}" ] || { status "Error: ORCHESTRATION_TOOL not found in ${software_file}"; exit 1; }

worker_script="${BUILD_HOME}/services/git/gitlab/${orchestration_tool}/get_release_asset.sh"
[ -x "${worker_script}" ] || { status "Error: GitLab release worker not found at ${worker_script}"; exit 1; }

exec "${worker_script}" "${1}" "${2}" "${3}" "${4}" "${5}"
