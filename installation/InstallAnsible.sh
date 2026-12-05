#!/bin/sh
#: Name:        InstallAnsible.sh
#: Purpose:     This script will install ansible
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallAnsible.sh [options]
#:              InstallAnsible.sh [-h|--help]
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

#CLOUDHOST="$(${BUILD_HOME}/helpers/services/GetVariableValue.sh CLOUDHOST)"
#BUILD_IDENTIFIER="$(${BUILD_HOME}/helpers/services/GetVariableValue.sh BUILD_IDENTIFIER)"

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
update_command="${manager} ${options} update "

if [ "${manager}" != "" ]
then
	if [ "${buildos}" = "ubuntu" ]
	then

		if [ ! -d ${BUILD_HOME}/runtime/ansible-env ]
		then
			"${MKDIR}" -p ${BUILD_HOME}/runtime/ansible-env
		fi

		python_version="$(python3 --version | ${AWK} '{print $NF}' | cut -d. -f1,2)"

		eval ${update_command}
		eval ${install_command} python${python_version}-venv ${tail_options}
		eval ${install_command} ansible-core ${tail_options}

		python3 -m venv ${BUILD_HOME}/runtime/ansible-env
		. ${BUILD_HOME}/runtime/ansible-env/bin/activate
		pip install --upgrade pip
	fi

	if [ "${buildos}" = "debian" ]
	then

		if [ ! -d ${BUILD_HOME}/runtime/ansible-env ]
		then
			"${MKDIR}" -p ${BUILD_HOME}/runtime/ansible-env
		fi

		python_version="$(python3 --version | ${AWK} '{print $NF}' | cut -d. -f1,2)"

		eval ${update_command}
		eval ${install_command} python${python_version}-venv ${tail_options}
		eval ${install_command} ansible-core ${tail_options}

		python3 -m venv ${BUILD_HOME}/runtime/ansible-env
		. ${BUILD_HOME}/runtime/ansible-env/bin/activate
		pip install --upgrade pip
	fi
fi
