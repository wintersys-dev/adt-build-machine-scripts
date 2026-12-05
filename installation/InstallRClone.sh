#!/bin/sh
#: Name:        InstallRClone.sh
#: Purpose:     This script will install rclone
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallRClone.sh [options]
#:              InstallRClone.sh [-h|--help]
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

install_script="//rclone.org/install.sh"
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

cwd="$(${PWD})"

if [ "${manager}" != "" ]
then
	if [ "${buildos}" = "ubuntu" ]
	then
		if [ "$(${GREP} "^DATASTORETOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} rclone:repo)" != "" ]
		then
			eval ${install_command} rclone ${tail_options}
		fi
		if [ "$(${GREP} "^DATASTORETOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} rclone:binary)" != "" ]
		then
			eval ${install_command} unzip ${tail_options}
			cd /opt
			"${WGET}" https://downloads.rclone.org/rclone-current-linux-amd64.zip
			"${UNZIP}" /opt/rclone*.zip
			"${CP}" rclone*amd64/rclone "${RCLONE}"
			cd ${cwd}
		fi
		if [ "$(${GREP} "^DATASTORETOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} rclone:script)" != "" ]
		then
			"${CURL}" https:"${install_script}" | /usr/bin/bash
			cd ${cwd}
		fi
		if [ "$(${GREP} "^DATASTORETOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} rclone:source)" != "" ]
		then
			"${install_go_script}" ${buildos}
			cd /opt
			"${clone_repository_script}" "rclone" "master" "." "github" "rclone"
			cd /opt/rclone
			"${GO}" build
			"${MV}" /opt/rclone/rclone "${RCLONE}"
			"${RM}" -r /opt/rclone
			cd ${cwd}
		fi
	fi

	if [ "${buildos}" = "debian" ]
	then
		if [ "$(${GREP} "^DATASTORETOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} rclone:repo)" != "" ]
		then
			eval ${install_command} rclone ${tail_options}
		fi
		if [ "$(${GREP} "^DATASTORETOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} rclone:binary)" != "" ]
		then
			eval ${install_command} unzip ${tail_options}
			cd /opt
			"${WGET}" https://downloads.rclone.org/rclone-current-linux-amd64.zip
			"${UNZIP}" /opt/rclone*.zip
			"${CP}" rclone*amd64/rclone "${RCLONE}"
			cd ${cwd}
		fi
		if [ "$(${GREP} "^DATASTORETOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} rclone:script)" != "" ]
		then
			"${CURL}" https:"${install_script}" | /usr/bin/bash
			cd ${cwd}
		fi
		if [ "$(${GREP} "^DATASTORETOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} rclone:source)" != "" ]
		then
			"${install_go_script}" ${buildos}
			cd /opt
			"${clone_repository_script}" "rclone" "master" "." "github" "rclone"
			cd /opt/rclone
			"${GO}" build
			"${MV}" /opt/rclone/rclone "${RCLONE}"
			"${RM}" -r /opt/rclone
			cd ${cwd}
		fi
	fi
fi
