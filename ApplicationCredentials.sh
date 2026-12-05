#!/bin/sh
#: Name:        ApplicationCredentials.sh
#: Purpose:     You can use this script to get the credentials for your application when you are
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ApplicationCredentials.sh [options]
#:              ApplicationCredentials.sh [-h|--help]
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

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

cloudhost="${1}"
build_identifier="${2}"

if [ "${cloudhost}" = "" ]
then
	CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
else
	CLOUDHOST="${cloudhost}"
fi

if [ "${build_identifier}" = "" ]
then
	BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
else
	BUILD_IDENTIFIER="${build_identifier}"
fi

if [ -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/application_credentials.dat ]
then
	"${CAT}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/application_credentials.dat
else
	"${ECHO}" "Couldn't find any credentials for your application, sorry"
fi
