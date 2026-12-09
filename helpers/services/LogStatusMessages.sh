#!/bin/sh
#: Name:        LogStatusMessages.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (LogStatusMessages.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       LogStatusMessages.sh [options]
#:              LogStatusMessages.sh [-h|--help]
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


BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

CLOUDHOST="$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST)"
BUILD_IDENTIFIER="$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER)"

blue="$(${PRINTF} '\033[34m')"
purple="$(${PRINTF} '\033[35m')"
cyan="$(${PRINTF} '\033[36m')"
orange="$(${PRINTF} '\033[33m')"
green="$(${PRINTF} '\033[32m')"
reset="$(${PRINTF} '\033[0m')"

figlet="0"
if [ "${2}" != "" ]
then
	if [ "${2}" = "blue" ]
	then
		colour="${blue}"
	elif [ "${2}" = "purple" ]
	then
		colour="${purple}"
	elif [ "${2}" = "cyan" ]
	then
		colour="${cyan}"
	elif [ "${2}" = "orange" ]
	then
		colour="${orange}"
	elif [ "${2}" = "green" ]
	then
		colour="${green}"
	elif [ "${2}" = "figlet" ]
	then
		figlet="1"
	fi
else
	colour=""
	reset=""
fi

status_file="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/build_status_stream.log"

message="${1}"
echo_to_output="${2}"

if [ "${message}" != "" ]
then
	if [ "${figlet}" = "0" ]
	then
		if [ "${echo_to_output}" != "no" ]
		then
			"${ECHO}" "${colour}${message}${reset}"
		fi
		"${ECHO}" "${message}" >> ${status_file}
	else
		"${FIGLET}" "${message}" | "${TEE}" -a "${status_file}"
	fi
fi
