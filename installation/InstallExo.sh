#!/bin/sh
#: Name:        InstallExo.sh
#: Purpose:     This script will install the exo utility
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallExo.sh [options]
#:              InstallExo.sh [-h|--help]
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

install_latest_script="//raw.githubusercontent.com/exoscale/cli/master/install-latest.sh"
install_go_script="${BUILD_HOME}/installation/InstallGo.sh"
clone_repository_script="${BUILD_HOME}/services/git/CloneRepository.sh"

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

manager=""
options=""
tail_options=""
if [ "$(${GREP} "^PACKAGEMANAGER:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $NF}')" = "apt" ]
then
	manager="${APT}"
	options="-o DPkg::Lock::Timeout=-1 -o Dpkg::Use-Pty=0 -qq -y"
elif [ "$(${GREP} "^PACKAGEMANAGER:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $NF}')" = "apt-get" ]
then
	manager="${APT_GET}"
	options="-o DPkg::Lock::Timeout=-1 -o Dpkg::Use-Pty=0 -qq -y"
elif [ "$(${GREP} "^PACKAGEMANAGER:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $NF}')" = "nala" ]
then
	manager="${NALA}"
	tail_options="-y"
elif [ "$(${GREP} "^PACKAGEMANAGER:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $NF}')" = "aptitude" ]
then
	manager="${APTITUDE}"
	options="-y -o Dpkg::Options::='--force-confdef' -o Dpkg::Options::='--force-confold'"
fi

export DEBIAN_FRONTEND=noninteractive
install_command="${manager} ${options} install "

if [ ! -f /usr/bin/exo ]
then
	if [ "${buildos}" = "ubuntu" ]
	then
		if [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:exo:repo)" != "" ]
		then
			"${CURL}" -fsSL https:"${install_latest_script}" | /bin/sh >/dev/null
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:exo:source)" != "" ]
		then
			${install_command} build-essential ${tail_options}
			"${install_go_script}" ${buildos}
			if [ ! -d /opt/exoscale ]
			then
				"${MKDIR}" /opt/exoscale
			fi
			cd /opt/exoscale
			"${clone_repository_script}" "cli" "master" "." "github" "exoscale"
			cd /opt/exoscale/cli
			"${MAKE}" build
			"${LN}" -s /opt/exoscale/cli/bin/exo "${EXO}"
			cd ${BUILD_HOME}
		fi
	fi

	if [ "${buildos}" = "debian" ]
	then
		if [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:exo:repo)" != "" ]
		then
			"${CURL}" -fsSL https:"${install_latest_script}" | /bin/sh >/dev/null
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:exo:source)" != "" ]
		then
			${install_command} build-essential ${tail_options}
			"${install_go_script}" ${buildos}
			if [ ! -d /opt/exoscale ]
			then
				"${MKDIR}" /opt/exoscale
			fi
			cd /opt/exoscale
			"${clone_repository_script}" "cli" "master" "." "github" "exoscale"
			cd /opt/exoscale/cli
			"${MAKE}" build
			"${LN}" -s /opt/exoscale/cli/bin/exo "${EXO}"
			cd ${BUILD_HOME}
		fi
	fi
fi
