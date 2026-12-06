#!/bin/sh
#: Name:        HardcoreADTWrapper.sh
#: Purpose:     This is just a wrapper which adjusts the SSH connection timeouts so that connections
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       HardcoreADTWrapper.sh [options]
#:              HardcoreADTWrapper.sh [-h|--help]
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
#set -e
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

	BUILD_HOME="$(${PWD})"
export HOME="/root"

run_service_command_script="${BUILD_HOME}/helpers/services/RunServiceCommand.sh"
expedited_agile_deployment_toolkit_script="./ExpeditedAgileDeploymentToolkit.sh"

script_dir="$(CDPATH= cd -P -- "$(dirname -- "$0")" && pwd -P))"
current_dir="$(pwd -P)"

# 3. Compare the two paths
if [ "$script_dir" = "$current_dir" ]
then
	echo "This script needs to be run from the directory it is in which is ${script_dir}. The directory you are running it from is ${current_dir}."
fi

actioned="0"
if [ -f /etc/ssh/ssh_config ] && [ "$(${GREP} 'ServerAliveInterval 60' /etc/ssh/ssh_config)" = "" ]
then
	"${ECHO}" "ServerAliveInterval 60" >> /etc/ssh/ssh_config
	"${ECHO}" "ServerAliveCountMax 20" >> /etc/ssh/ssh_config
	actioned="1"
fi

if [ -f /etc/ssh/sshd_config ] && [ "$(${GREP} 'ClientAliveInterval 60' /etc/ssh/sshd_config)" = "" ]
then
	"${ECHO}" "ClientAliveInterval 60
	TCPKeepAlive yes
	ClientAliveCountMax 10000" >> /etc/ssh/sshd_config

	"${run_service_command_script}" ssh restart
	actioned="1"
fi

export HARDCORE="1"
"${TOUCH}" /root/HARDCORE

"${STTY}" -echo
"${CHMOD}" 755 ExpeditedAgileDeploymentToolkit.sh

# In your terminal or HardcoreADTWrapper.sh:
set -a
. /root/build_environment
set +a

"${expedited_agile_deployment_toolkit_script}"
#. ./ExpeditedAgileDeploymentToolkit.sh
