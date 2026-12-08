#!/bin/sh
#: Name:         InitialiseCredentials.sh
#: Purpose:      Generates randomized credentials for a self-managed database and persists them to the toolkit configuration.
#: Author:       Peter Winter
#: Date:         16/12/2026
#: Version:      1.0
#:
#: Dependencies: OpenSSL, Environment.sh, SetVariableValue.sh
#:
#: Usage:        InitialiseCredentials.sh
#:               InitialiseCredentials.sh [-h|--help]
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
############################################################################


set -e

# Resolve the toolkit root directory from the system tracking file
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

set_variable_value_script="${BUILD_HOME}/helpers/services/SetVariableValue.sh"

# Self-managed database strategy: generate randomized alphanumeric credentials via OpenSSL
DB_NAME="n$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-8 | "${TR}" '[:upper:]' '[:lower:]')n"
DB_PASSWORD="p$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-8 | "${TR}" '[:upper:]' '[:lower:]')p"
DB_USERNAME="u$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-8 | "${TR}" '[:upper:]' '[:lower:]')u"
DB_IDENTIFIER="self-managed"

# Persist final resolved database parameters into the global toolkit configuration
"${set_variable_value_script}" "DB_NAME=${DB_NAME}"
"${set_variable_value_script}" "DB_PASSWORD=${DB_PASSWORD}"
"${set_variable_value_script}" "DB_USERNAME=${DB_USERNAME}"
"${set_variable_value_script}" "DB_PORT=${DB_PORT}"
"${set_variable_value_script}" "DB_IDENTIFIER=${DB_IDENTIFIER}"

exit 0
