#!/bin/sh
#: Name:        InstallLinodeCLI.sh
#: Purpose:     This script will install the linode cli
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallLinodeCLI.sh [options]
#:              InstallLinodeCLI.sh [-h|--help]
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

run_service_command_script="${BUILD_HOME}/helpers/services/RunServiceCommand.sh"

set -x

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

if [ ! -f /usr/local/bin/linode-cli ]
then
	if [ "${buildos}" = "ubuntu" ]
	then
		if [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:linode-cli:snap)" != "" ]
		then
			eval ${install_command} snapd ${tail_options}
			"${run_service_command_script}" ssh restart
			snap="$(${WHEREIS} snap | ${AWK} -F':' '{print $NF}' | "${AWK}" '{print $1}')"
			${snap} install linode-cli
			"${LN}" -s /snap/bin/linode-cli /usr/local/bin/linode-cli
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:linode-cli:pipx)" != "" ]
		then
			eval ${install_command} pipx ${tail_options}
			if [ -f /usr/local/bin/linode-cli ]
			then
				"${PIPX}" upgrade linode-cli
			else
				"${PIPX}" install linode-cli
				"${PIPX}" ensurepath
				"${LN}" -s /root/.local/bin/linode-cli /usr/local/bin/linode-cli
			fi
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:linode-cli:pip)" != "" ]
		then
			if [ ! -d ${BUILD_HOME}/runtime/linode-env ]
			then
				"${MKDIR}" -p ${BUILD_HOME}/runtime/linode-env
			fi

			${install_command} python3 python3-venv python3-pip ${tail_options}
			python3 -m venv ${BUILD_HOME}/runtime/linode-env
			. ${BUILD_HOME}/runtime/linode-env/bin/activate

			pip install --upgrade pip
			pip install linode-cli
			pip install boto3

			"${ECHO}" "BUILD_HOME=$(cat /home/buildhome.dat)" >  /usr/local/bin/linode-cli
			"${ECHO}" ". ${BUILD_HOME}/runtime/linode-env/bin/activate" >> /usr/local/bin/linode-cli
			"${ECHO}" 'exec  ${BUILD_HOME}/runtime/linode-env/bin/linode-cli "$@"' >> /usr/local/bin/linode-cli
			"${CHOWN}" root:root /usr/local/bin/linode-cli
			"${CHMOD}" 750 /usr/local/bin/linode-cli
		fi
	fi

	if [ "${buildos}" = "debian" ]
	then
		if [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:linode-cli:snap)" != "" ]
		then
			eval ${install_command} snapd ${tail_options}
			"${run_service_command_script}" ssh restart
			snap="$(${WHEREIS} snap | ${AWK} -F':' '{print $NF}' | "${AWK}" '{print $1}')"
			${snap} install linode-cli
			"${LN}" -s /snap/bin/linode-cli /usr/local/bin/linode-cli
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:linode-cli:pipx)" != "" ]
		then
			eval ${install_command} pipx ${tail_options}
			if [ -f /usr/local/bin/linode-cli ]
			then
				"${PIPX}" upgrade linode-cli
			else
				"${PIPX}" install linode-cli
				"${PIPX}" ensurepath
				"${LN}" -s /root/.local/bin/linode-cli /usr/local/bin/linode-cli
			fi
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:linode-cli:pip)" != "" ]
		then
			if [ ! -d ${BUILD_HOME}/runtime/linode-env ]
			then
				"${MKDIR}" -p ${BUILD_HOME}/runtime/linode-env
			fi

			${install_command} python3 python3-venv python3-pip ${tail_options}
			python3 -m venv ${BUILD_HOME}/runtime/linode-env
			. ${BUILD_HOME}/runtime/linode-env/bin/activate

			pip install --upgrade pip
			pip install linode-cli
			pip install boto3

			"${ECHO}" "BUILD_HOME=$(cat /home/buildhome.dat)" >  /usr/local/bin/linode-cli
			"${ECHO}" ". ${BUILD_HOME}/runtime/linode-env/bin/activate" >> /usr/local/bin/linode-cli
			"${ECHO}" 'exec  ${BUILD_HOME}/runtime/linode-env/bin/linode-cli "$@"' >> /usr/local/bin/linode-cli
			"${CHOWN}" root:root /usr/local/bin/linode-cli
			"${CHMOD}" 750 /usr/local/bin/linode-cli

			#       elif ( [ "$(/bin/grep "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | /bin/grep CLOUDCLITOOL:linode-api:ansible)" != "" ] )
			#    then
			#                       #make this work on ubuntu too and ansible is always being installed need to make it so that ansible is only installed when needed
			#               eval ${install_command} pipx ${tail_options}
			#       /usr/bin/pipx install linode-api
			#               ansible-galaxy collection install linode.cloud
			#               ansible-galaxy collection install ansible.utils
			#       fi
		fi
	fi
fi
