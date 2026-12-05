#!/bin/sh
#: Name:        OverrideTemplate.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (OverrideTemplate.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       OverrideTemplate.sh [options]
#:              OverrideTemplate.sh [-h|--help]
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

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"

if [ "${CLOUDHOST}" = "digitalocean" ]
then
	while read line
	do
		variables="${variables} $(${ECHO} ${line} | ${GREP} "^export" | ${AWK} -F'=' '{print $1}' | "${AWK}" '{print $NF}' | "${SED}" '/^$/d')"
	done < /root/Environment.env

	for variable in ${variables}
	do
		"${SED}" -i "/${variable}=/d" ${templatefile}
		eval "payload=\${$variable}"
		"${ECHO}" "export ${variable}=\"${payload}\"" >> ${templatefile}
	done
fi

if [ "${CLOUDHOST}" = "exoscale" ]
then
	while read line
	do
		variables="${variables} $(${ECHO} ${line} | ${GREP} "^export" | ${AWK} -F'=' '{print $1}' | "${AWK}" '{print $NF}' | "${SED}" '/^$/d')"
	done < /root/Environment.env

	for variable in ${variables}
	do
		"${SED}" -i "/${variable}=/d" ${templatefile}
		eval "payload=\${$variable}"
		"${ECHO}" "export ${variable}=\"${payload}\"" >> ${templatefile}
	done
fi

if [ "${CLOUDHOST}" = "linode" ]
then
	if [ -f /root/StackScript ]
	then
		while read line
		do
			variables="${variables} $(${ECHO} ${line} | ${GREP} "UDF" | ${AWK} -F'"' '{print $2}' | "${SED}" '/^$/d')"
		done < /root/StackScript
	elif [ -f /root/Environment.env ]
	then
		while read line
		do
			variables="${variables} $(${ECHO} ${line} | ${GREP} "^export" | ${AWK} -F'=' '{print $1}' | "${AWK}" '{print $NF}' | "${SED}" '/^$/d')"
		done < /root/Environment.env
	fi

	for variable in ${variables}
	do
		"${SED}" -i "/${variable}=/d" ${templatefile}
		eval "payload=\${$variable}"
		"${ECHO}" "export ${variable}=\"${payload}\"" >> ${templatefile}
	done
fi

if [ "${CLOUDHOST}" = "vultr" ]
then
	while read line
	do
		variables="${variables} $(${ECHO} ${line} | ${GREP} "^export" | ${AWK} -F'=' '{print $1}' | "${AWK}" '{print $NF}' | "${SED}" '/^$/d')"
	done < /root/Environment.env

	for variable in ${variables}
	do
		"${SED}" -i "/${variable}=/d" ${templatefile}
		eval "payload=\${$variable}"
		"${ECHO}" "export ${variable}=\"${payload}\"" >> ${templatefile}
	done
fi
