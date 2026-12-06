#!/bin/sh
#: Name:        InstallS5CMD.sh
#: Purpose:     Install S5CMD tool
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallS5CMD.sh [options]
#:              InstallS5CMD.sh [-h|--help]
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

install_jq_script="${BUILD_HOME}/installation/InstallJQ.sh"
install_go_script="${BUILD_HOME}/installation/InstallGo.sh"

if [ "$1" != "" ]
then
	buildos="${1}"
fi

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

if [ "${buildos}" = "ubuntu" ]
then
	"${install_jq_script}" ${buildos}
	if [ "$(${GREP} "^DATASTORETOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} s5cmd:binary)" != "" ]
	then
		"${WGET}" "$(${WGET} -q -O - https://api.github.com/repos/peak/s5cmd/releases/latest  | ${JQ} -r '.assets[] | select (.name | contains ("amd64"))'.browser_download_url)"
		"${DPKG}" -i ./s5cmd_*_linux_amd64.deb
		"${RM}" ./s5cmd_*_linux_amd64.deb
	fi
	if [ "$(${GREP} "^DATASTORETOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} s5cmd:source)" != "" ]
	then
		"${install_go_script}" ${buildos}
		GOBIN=$("${PWD}") "${GO}" install github.com/peak/s5cmd/v2@latest
		"${MV}" ./s5cmd "${S5CMD}"
	fi
fi

if [ "${buildos}" = "debian" ]
then
	"${install_jq_script}" ${buildos}
	if [ "$(${GREP} "^DATASTORETOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} s5cmd:binary)" != "" ]
	then
		"${WGET}" "$(${WGET} -q -O - https://api.github.com/repos/peak/s5cmd/releases/latest  | ${JQ} -r '.assets[] | select (.name | contains ("amd64"))'.browser_download_url)"
		"${DPKG}" -i ./s5cmd_*_linux_amd64.deb
		"${RM}" ./s5cmd_*_linux_amd64.deb
	fi
	if [ "$(${GREP} "^DATASTORETOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} s5cmd:source)" != "" ]
	then
		"${install_go_script}" ${buildos}
		GOBIN=$("${PWD}") "${GO}" install github.com/peak/s5cmd/v2@latest
		"${MV}" ./s5cmd "${S5CMD}"
	fi
fi
