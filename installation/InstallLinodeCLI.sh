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

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

run_service_command_script="${BUILD_HOME}/helpers/services/RunServiceCommand.sh"

if [ "${1}" != "" ]
then
	buildos="${1}"
fi

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

if [ ! -d ${BUILD_HOME}/runtime/linode-env ]
then
	"${MKDIR}" -p ${BUILD_HOME}/runtime/linode-env
fi

${BUILD_HOME}/installation/nala_wrapper.sh install python3 python3-venv python3-pip -y
"${PYTHON3}" -m venv ${BUILD_HOME}/runtime/linode-env
. ${BUILD_HOME}/runtime/linode-env/bin/activate

"${PIP}" install --upgrade pip
"${PIP}" install linode-cli
"${PIP}" install boto3

"${ECHO}" "BUILD_HOME=$(cat /home/buildhome.dat)" >  /usr/local/bin/linode-cli
"${ECHO}" ". ${BUILD_HOME}/runtime/linode-env/bin/activate" >> /usr/local/bin/linode-cli
"${ECHO}" 'exec  ${BUILD_HOME}/runtime/linode-env/bin/linode-cli "$@"' >> /usr/local/bin/linode-cli
"${CHOWN}" root:root /usr/local/bin/linode-cli
"${CHMOD}" 750 /usr/local/bin/linode-cli
