#!/bin/sh
#: Name:        SelectBuildIdentifier.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (SelectBuildIdentifier.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       SelectBuildIdentifier.sh [options]
#:              SelectBuildIdentifier.sh [-h|--help]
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

log_initial_status_messages_script="${BUILD_HOME}/helpers/services/LogInitialStatusMessages.sh"
is_hardcore_build_script="${BUILD_HOME}/helpers/services/IsHardcoreBuild.sh"

status () {
	"${log_initial_status_messages_script}" "${1}"
}

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

cloudhost="${1}"

while [ "${build_identifier}" = "" ] && [ "$("${is_hardcore_build_script}")" = "0" ]
do
	status ""
	status ""
	status "##################################################################################################"
	status "#####Can you give us a BUILD IDENTIFIER for this build run. What you tell us here will override any"
	status "value that has been defined in your template"
	status "If you want to have numbered builds you shouldn't write 'build-1', 'build-2' and so on because of"
	status "Possible truncation. Rather, you should write '1-build', '2-build'"
	status "###################################################################################################"
	status "Enter Build Identifier please:"

	read build_identifier

	while [ "${build_identifier}" = "" ]
	do
		status "The build identifier can't be blank, try again...."
		read build_identifier
	done

	if [ -d ${BUILD_HOME}/runtime/${cloudhost}/${build_identifier} ]
	then
		status ""
		status "#################################################################################################################"
		status "You already have a directory structure matching build identifier ${build_identifier}"
		status "If you are VERY sure this is OK and you want to continue enter (Y|y) anything else to select a new build identifier"
		status "#################################################################################################################"
		read response
		if [ "${response}" != "Y" ] && [ "${response}" != "y" ]
		then
			build_identifier=""
		fi
	fi
done

build_identifier="$(${ECHO} ${build_identifier} | ${TR} '[:upper:]' '[:lower:]' | "${CUT}" -c -12)"

if [ ! -d ${BUILD_HOME}/runtime ]
then
	"${MKDIR}" ${BUILD_HOME}/runtime
fi

"${ECHO}" "${build_identifier}" > ${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER
