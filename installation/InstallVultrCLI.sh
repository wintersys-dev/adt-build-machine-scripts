#!/bin/sh
#: Name:        InstallVultrCLI.sh
#: Purpose:     This script will install the Vultr CLI toolkit
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallVultrCLI.sh [options]
#:              InstallVultrCLI.sh [-h|--help]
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

install_go_script="${BUILD_HOME}/installation/InstallGo.sh"

if [ "${1}" != "" ]
then
	buildos="${1}"
fi

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

if [ ! -f /usr/bin/vultr ]
then
	if [ "${buildos}" = "ubuntu" ]
	then
		if [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:vultr:binary)" != "" ]
		then
			vultr_cli_version="$(${CURL} -L https://api.github.com/repos/vultr/vultr-cli/releases/latest | ${JQ} -r '.name')"
			"${WGET}" -c https://github.com/vultr/vultr-cli/releases/download/${vultr_cli_version}/vultr-cli_${vultr_cli_version}_linux_amd64.tar.gz -O- | "${TAR}" -xz -C /usr/bin
			"${MV}" "${VULTR_CLI}" "${VULTR}"
			"${CHOWN}" root:root "${VULTR}"
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:vultr:source)" != "" ]
		then
			"${install_go_script}" ${buildos}
			"${GO}" install github.com/vultr/vultr-cli/v3@latest
			vultr_bin="$(${FIND} / -name "vultr-cli" -print | ${GREP} "bin/vultr-cli")"
			"${LN}" -s ${vultr_bin} "${VULTR}"
		fi
	fi

	if [ "${buildos}" = "debian" ]
	then
		if [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:vultr:binary)" != "" ]
		then
			vultr_cli_version="$(${CURL} -L https://api.github.com/repos/vultr/vultr-cli/releases/latest | ${JQ} -r '.name')"
			"${WGET}" -c https://github.com/vultr/vultr-cli/releases/download/${vultr_cli_version}/vultr-cli_${vultr_cli_version}_linux_amd64.tar.gz -O- | "${TAR}" -xz -C /usr/bin
			"${MV}" "${VULTR_CLI}" "${VULTR}"
			"${CHOWN}" root:root "${VULTR}"
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:vultr:source)" != "" ]
		then
			"${install_go_script}" ${buildos}
			"${GO}" install github.com/vultr/vultr-cli/v3@latest
			vultr_bin="$(${FIND} / -name "vultr-cli" -print | ${GREP} "bin/vultr-cli")"
			"${LN}" -s ${vultr_bin} "${VULTR}"
		fi
	fi
fi
