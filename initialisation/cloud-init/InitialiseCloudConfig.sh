#!/bin/sh
#: Name:        InitialiseCloudConfig.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (InitialiseCloudConfig.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseCloudConfig.sh [options]
#:              InitialiseCloudConfig.sh [-h|--help]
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


machine_type="${1}"
machine_type_upper="$(${ECHO} ${1} | ${TR} '[:lower:]' '[:upper:]')"
server_name="${2}"

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

CLOUDHOST="$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST)"
BUILD_IDENTIFIER="$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER)"

if [ -f  ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/${machine_type}.yaml ]
then
	server_name_match="$(${GREP} "^hostname: " ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/${machine_type}.yaml | ${AWK} '{print $NF}')"
	"${SED}" -i "s/XXXX${machine_type_upper}_HOSTNAMEXXXX/${server_name}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/${machine_type}.yaml
	"${SED}" -i "s/${server_name_match}/${server_name}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/${machine_type}.yaml
	# cloud_config="$(/bin/cat ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/${machine_type}.yaml)"
fi
