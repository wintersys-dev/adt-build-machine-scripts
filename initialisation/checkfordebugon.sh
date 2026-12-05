#!/bin/sh
#: Name:        checkfordebugon.sh
#: Purpose:     Pre-deployment audit to detect 'set -x' / xtrace in toolkit scripts
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       checkfordebugon.sh [options]
#:              checkfordebugon.sh [-h|--help]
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

status () {
	"${ECHO}" "${1}" | "${TEE}" /dev/fd/3 2>/dev/null
	script_name="$(${ECHO} ${0} | ${AWK} -F'/' '{print $NF}')"
	"${ECHO}" "${script_name}: ${1}" >> /dev/fd/4
}

BUILD_HOME="$(cat /home/buildhome.dat 2>/dev/null)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

BUILD_HOME="${BUILD_HOME:-$(pwd)}"

if [ ! -d "${BUILD_HOME}" ]
then
	status "Directory ${BUILD_HOME} not found, skipping xtrace audit."
	exit 0
fi

# Retrieve ADT mode flags via GetVariableValue.sh if available, otherwise fall back to environment
if [ -x "${get_variable_value_script}" ]
then
	PRODUCTION="$("${get_variable_value_script}" PRODUCTION)"
	DEPLOYMENT_MODE="$("${get_variable_value_script}" DEPLOYMENT_MODE)"
fi

# Scan all shell scripts across ${BUILD_HOME}
MATCHES="$(${FIND} "${BUILD_HOME}" -type f -name "*.sh" -exec ${GREP} -nE \
'(^|[[:space:];])(set[[:space:]]+-[[:alpha:]]*x|set[[:space:]]+-o[[:space:]]+xtrace|#!/.*(ba)?sh[[:space:]]+-[[:alpha:]]*x)' \
/dev/null {} +)"

if [ -n "${MATCHES}" ]
then
	status "################################################################################"
	status "WARNING: Shell debug tracing (set -x / xtrace) detected in the following scripts:"
	status "${MATCHES}"
	status "################################################################################"

	# ADT templates use PRODUCTION="1" or DEPLOYMENT_MODE="PRODUCTION" (note: ADT docs also reference typo "PRODUCTIOM")
	if [ "${PRODUCTION}" = "1" ] || [ "${DEPLOYMENT_MODE}" = "PRODUCTION" ] || [ "${DEPLOYMENT_MODE}" = "PRODUCTIOM" ]; then
	status "ERROR: Aborting deployment because xtrace is enabled while in PRODUCTION mode."
	exit 1
else
	status "NOTICE: Continuing build because toolkit is in DEVELOPMENT mode."
	exit 0
fi
fi

status "OK: No shell debug tracing detected across ${BUILD_HOME}."
exit 0
