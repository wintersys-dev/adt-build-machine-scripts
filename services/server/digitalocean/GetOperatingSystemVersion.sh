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

if [ -z "${1}" ] || [ -z "${2}" ]
then
	status "Error: Buildos and buildos_version arguments are required."
	status "Usage: $0 <buildos> <buildos_version>"
	exit 1
fi

buildos="${1}"
buildos_version="${2}"

if [ "${buildos}" = "ubuntu" ]
then
	buildos_version="$(${ECHO} ${buildos_version} | ${SED} 's/\./-/g')"
	"${ECHO}" "ubuntu-${buildos_version}-x64"
elif [ "${buildos}" = "debian" ]
then
	"${ECHO}" "debian-${buildos_version}-x64"
fi
