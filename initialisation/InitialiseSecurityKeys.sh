#!/bin/sh
#: Name:        InitialiseSecurityKeys.sh
#: Purpose:     Removes stale SSH build keys and generates fresh cryptographic key pairs (rsa, ecdsa, or ed25519) for infrastructure provisioning.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseSecurityKeys.sh [-h|--help]
#:              Parameters:
#:              None
#:              Environment:
#:              BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:              Dependencies:
#:              - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:              - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:              - External binaries: echo, grep, cut, cat, pwd, mkdir, rm, ssh-keygen, chmod
#:              Exit Codes:
#:              0          Security keys generated and permissions applied cleanly
#:              1          Layout faults, missing configuration variables, unsupported algorithm, or keygen failure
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
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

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

# Extract cloudhost, build identifier, and SSH key algorithm settings
cloudhost="$("${get_variable_value_script}" CLOUDHOST)"
build_identifier="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
algorithm="$("${get_variable_value_script}" ALGORITHM)"

if [ -z "${cloudhost}" ] || [ -z "${build_identifier}" ] || [ -z "${algorithm}" ]
then
	"${ECHO}" "Missing required configuration (CLOUDHOST, BUILD_IDENTIFIER, or ALGORITHM)" >&2
	exit 1
fi

keys_dir="${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}/keys"
build_key="${keys_dir}/id_${algorithm}_AGILE_DEPLOYMENT_BUILD_KEY_${build_identifier}"

if [ ! -d "${keys_dir}" ]
then
	"${MKDIR}" -p "${keys_dir}"
else
	"${RM}" -f "${keys_dir:?}"/*
fi

status "Generating ${algorithm} SSH security key pair for build ${build_identifier}"

case "${algorithm}" in
	rsa)
		"${SSH_KEYGEN}" -t rsa -b 4096 -N "" -f "${build_key}"
		;;
	ecdsa)
		"${SSH_KEYGEN}" -t ecdsa -b 521 -N "" -f "${build_key}"
		;;
	ed25519)
		"${SSH_KEYGEN}" -t ed25519 -N "" -f "${build_key}"
		;;
	*)
		"${ECHO}" "Unsupported SSH key algorithm: ${algorithm}" >&2
		exit 1
		;;
esac

"${CHMOD}" 600 "${build_key}"
"${CHMOD}" 644 "${build_key}.pub"

exit 0
