#!/bin/sh
#: Name:        InitialiseDirectoryStructure.sh
#: Purpose:     Initialises and resets the runtime working directory structure on the build machine for a given cloudhost and build identifier.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseBuildMachineDirectories.sh <cloudhost> <build_identifier>
#:              InitialiseBuildMachineDirectories.sh [-h|--help]
#:              Parameters:
#:              $1         Target cloudhost identifier (e.g. "digitalocean", "exoscale", "vultr")
#:              $2         Unique build identifier string
#:              Environment:
#:              BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:              USER       Current system username for directory ownership assignment
#:              Dependencies:
#:              - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:              - External binaries: echo, grep, cut, cat, pwd, chown, chmod, mkdir, rm, id
#:              Exit Codes:
#:              0          Build machine runtime directory structure initialised cleanly
#:              1          Layout faults or missing required parameters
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

# Resolve the build-machine toolkit root directory from the server tracking file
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
	"${ECHO}" "Build root configuration file missing at /home/buildhome.dat" >&2
	exit 1
fi

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"

# Verify BUILD_HOME is set and points to a valid directory
if [ -z "${BUILD_HOME}" ] || [ ! -d "${BUILD_HOME}" ]
then
	"${ECHO}" "Build-machine toolkit root directory not found at ${BUILD_HOME}" >&2
	exit 1
fi

if [ "$(${PWD})" != "${BUILD_HOME}" ]
then
	cd "${BUILD_HOME}"
fi

status () {
	"${log_status_messages_script}" "${1}"
}

cloudhost="${1}"
build_identifier="${2}"

if [ -z "${cloudhost}" ] || [ -z "${build_identifier}" ]
then
	"${ECHO}" "Usage: InitialiseBuildMachineDirectories.sh <cloudhost> <build_identifier>" >&2
	exit 1
fi

current_user="${USER:-$(${ID} -un)}"
"${CHOWN}" -R "${current_user}" "${BUILD_HOME}/."
"${CHMOD}" -R 700 "${BUILD_HOME}/."

if [ ! -d "${HOME}/.ssh" ]
then
	"${MKDIR}" -p "${HOME}/.ssh"
	"${CHMOD}" 700 "${HOME}/.ssh"
fi

runtime_dir="${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}"

if [ ! -d "${runtime_dir}" ]
then
	"${MKDIR}" -p "${runtime_dir}"
else
	"${RM}" -f "${runtime_dir}"/* 2>/dev/null || true
fi

# Ensure clean working subdirectories exist (preserving existing SSL certificates)
for subdir in credentials keys ips cloud-init
do
	target_dir="${runtime_dir}/${subdir}"
	if [ ! -d "${target_dir}" ]
	then
		"${MKDIR}" -p "${target_dir}"
	else
		"${RM}" -rf "${target_dir:?}"/*
	fi
done

for persistent_subdir in ssl logs
do
	target_dir="${runtime_dir}/${persistent_subdir}"
	if [ ! -d "${target_dir}" ]
	then
		"${MKDIR}" -p "${target_dir}"
	fi
done

status "Initialised build machine working directories under ${runtime_dir}"

exit 0
