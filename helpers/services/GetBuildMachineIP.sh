#!/bin/sh
#: Name:        GetBuildMachineIP.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (GetBuildMachineIP.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       GetBuildMachineIP.sh [options]
#:              GetBuildMachineIP.sh [-h|--help]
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

export BUILD_MACHINE_IP="$(${WGET} http://ipinfo.io/ip -qO -)"

if [ "${BUILD_MACHINE_IP}" = "" ]
then
	export BUILD_MACHINE_IP="$(${CURL} -4 icanhazip.com)"
fi

if [ "${BUILD_MACHINE_IP}" = "" ]
then
	export BUILD_MACHINE_IP="$(${HOSTNAME} -I | ${AWK} '{print $1}')"
fi

if [ "${BUILD_MACHINE_IP}" = "" ]
then
	"${ECHO}" "Couldn't get build machine IP address after 3 separate attempts, having to exit"
	exit
else
	"${ECHO}" ${BUILD_MACHINE_IP}
fi
