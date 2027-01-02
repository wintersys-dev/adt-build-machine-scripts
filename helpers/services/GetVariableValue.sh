#!/bin/sh
#: Name:        GetVariableValue.sh
#: Path:        helpers/services/GetVariableValue.sh
#: Purpose:     Resolves configuration and runtime environment variables for the active
#:              build by walking /proc parent PIDs to locate build_environment.<PID>,
#:              falling back to the latest build_environment.* for standalone/cron calls.
#: Author:      Peter Winter
#: Date:        02/01/2027
#: Version:     2.0
#:
#: Usage:       GetVariableValue.sh <VARIABLE_NAME>
#:              GetVariableValue.sh [-h|--help]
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
set -eu

BUILD_HOME="$("${CAT:-cat}" /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

[ -n "${1:-}" ] || exit 0

# Walk parent PIDs to match the exact ExpeditedAgileDeploymentToolkit.sh instance that spawned this process
ENV_FILE=""
CUR_PID=$$
while [ -n "${CUR_PID}" ] && [ "${CUR_PID}" -gt 1 ]
do
	if [ -f "${BUILD_HOME}/runtime/build_environment.${CUR_PID}" ]
	then
		ENV_FILE="${BUILD_HOME}/runtime/build_environment.${CUR_PID}"
		break
	fi
	CUR_PID="$("${AWK:-awk}" '/^PPid:/ {print $2}' "/proc/${CUR_PID}/status" 2>/dev/null || true)"
done

# Fallback to most recently updated build_environment.* when invoked from cron or standalone CLI
if [ -z "${ENV_FILE}" ]
then
	ENV_FILE="$("${LS:-ls}" -t "${BUILD_HOME}/runtime/build_environment."* 2>/dev/null | "${HEAD:-head}" -n 1 || true)"
fi

[ -n "${ENV_FILE}" ] && [ -r "${ENV_FILE}" ] || exit 1

"${GREP:-grep}" -E "^(export[[:space:]]+)?${1}=" "${ENV_FILE}" | "${TAIL:-tail}" -n 1 | "${SED:-sed}" -e 's/"//g' -e "s/'//g" -e 's/[^=]*=//'
