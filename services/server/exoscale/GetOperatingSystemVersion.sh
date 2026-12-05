#!/bin/sh
#: Name:        GetOperatingSystemVersion.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (GetOperatingSystemVersion.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       GetOperatingSystemVersion.sh [options]
#:              GetOperatingSystemVersion.sh [-h|--help]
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
if [ -r /home/buildhome.dat ]
then
	BUILD_HOME="$(cat /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi

fi

get_os_name_script="${BUILD_HOME}/helpers/services/GetOsName.sh"

if [ -z "${1}" ] || [ -z "${2}" ]
then
	status "Error: Buildos and buildos_version arguments are required."
	status "Usage: $0 <buildos> <buildos_version>"
	exit 1
fi

if [ "${buildos}" = "ubuntu" ]
then
	"${ECHO}" "Linux Ubuntu ${buildos_version} LTS 64-bit"
elif [ "${buildos}" = "debian" ]
then
	os_name="$("${get_os_name_script}" | ${SED} -e "s/\b\(.\)/\u\1/g")"
	if [ "${buildos_version}" = "13" ]
	then
		"${ECHO}" "Linux Debian ${buildos_version} (${os_name}) 64-bit"
	elif [ "${buildos_version}" = "14" ]
	then
		"${ECHO}" "Linux Debian ${buildos_version} (${os_name}) 64-bit"
	elif [ "${buildos_version}" = "15" ]
	then
		"${ECHO}" "Linux Debian ${buildos_version} (${os_name}) 64-bit"
	fi
fi
