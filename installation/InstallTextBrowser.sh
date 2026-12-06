#!/bin/sh
#: Name:        InstallTextBrowser.sh
#: Purpose:     Install the our text browser of choice
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallTextBrowser.sh [options]
#:              InstallTextBrowser.sh [-h|--help]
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

install_lynx_script="${BUILD_HOME}/installation/InstallLynx.sh"
install_w3_m_script="${BUILD_HOME}/installation/InstallW3M.sh"
install_e_links_script="${BUILD_HOME}/installation/InstallELinks.sh"

if [ "$1" != "" ]
then
	buildos="${1}"
fi

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

if [ "$(${GREP} "^TEXTBROWSER:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} lynx)" != "" ]
then
	"${install_lynx_script}" ${buildos}
elif [ "$(${GREP} "^TEXTBROWSER:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} w3m)" != "" ]
then
	"${install_w3_m_script}" ${buildos}
elif [ "$(${GREP} "^TEXTBROWSER:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} elinks)" != "" ]
then
	"${install_e_links_script}" ${buildos}
fi
