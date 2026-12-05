#!/bin/sh
#: Name:        InstallAcme.sh
#: Purpose:     This script will install the acme ssl certificate generation utility
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallAcme.sh [options]
#:              InstallAcme.sh [-h|--help]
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

acme_script="/.acme.sh/acme.sh"
acme_script_2="//raw.githubusercontent.com/acmesh-official/acme.sh/master/acme.sh"

if [ "${1}" != "" ]
then
	buildos="${1}"
fi

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

email="${2}"

if [ -f ~"${acme_script}" ]
then
	~"${acme_script}" --upgrade
else
	if [ "${buildos}" = "ubuntu" ]
	then
		if [ "$(${GREP} "^SSLCERTCLIENT:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} SSLCERTCLIENT:acme:acme.sh)" != "" ]
		then
			"${WGET}" -O -  https://get.acme.sh | /bin/sh -s email=${email}
		elif [ "$(${GREP} "^SSLCERTCLIENT:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} SSLCERTCLIENT:acme:github.com)" != "" ]
		then
			"${CURL}" https:"${acme_script_2}" | sh -s -- --install-online -m ${email}
		fi
	fi

	if [ "${buildos}" = "debian" ]
	then
		if [ "$(${GREP} "^SSLCERTCLIENT:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} SSLCERTCLIENT:acme:acme.sh)" != "" ]
		then
			"${WGET}" -O -  https://get.acme.sh | /bin/sh -s email=${email}
		elif [ "$(${GREP} "^SSLCERTCLIENT:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} SSLCERTCLIENT:acme:github.com)" != "" ]
		then
			"${CURL}" https:"${acme_script_2}" | sh -s -- --install-online -m ${email}
		fi
	fi
fi
