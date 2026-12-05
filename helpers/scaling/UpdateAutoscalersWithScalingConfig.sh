#!/bin/sh
#: Name:        UpdateAutoscalersWithScalingConfig.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (UpdateAutoscalersWithScalingConfig.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       UpdateAutoscalersWithScalingConfig.sh [options]
#:              UpdateAutoscalersWithScalingConfig.sh [-h|--help]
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

set -x

ip="${1}"

machine_type="autoscaler"
machine_type_token="as"

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"
CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"
SERVER_USER="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER)"
MACHINE_PUBLIC_KEYS="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/${machine_type}_${ip}keys"

if [ ! -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/scaling/scaling.conf ]
then
	exit
else
	sourcefile="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/scaling/scaling.conf"
	"${CP}" ${sourcefile} ${sourcefile}-incoming
fi

if [ ! -f ${MACHINE_PUBLIC_KEYS} ]
then
	"${SSH_KEYSCAN}"  -p ${SSH_PORT} ${ip} > ${MACHINE_PUBLIC_KEYS}
fi

if [ "$(${CAT} ${MACHINE_PUBLIC_KEYS})" = "" ]
then
	"${ECHO}" "Couldn't initiate ssh key scan please try again (make sure the machine is online"
	"${RM}" ${MACHINE_PUBLIC_KEYS}
	exit
fi
"${SSH}" -o ConnectTimeout=5 -o ConnectionAttempts=2 -o UserKnownHostsFile=${MACHINE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -p ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${SERVER_USER}@${ip} "${MKDIR} -p /home/${SERVER_USER}/runtime/scaling" 2>/dev/null
"${SCP}" -o ConnectTimeout=5 -o ConnectionAttempts=2 -o UserKnownHostsFile=${MACHINE_PUBLIC_KEYS} -o StrictHostKeyChecking=yes -P ${SSH_PORT} -i ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER} ${sourcefile}-incoming ${SERVER_USER}@${ip}:/home/${SERVER_USER}/runtime/scaling
