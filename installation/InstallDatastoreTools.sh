#!/bin/sh
#: Name:        InstallDatastoreTools.sh
#: Purpose:     Install the tools for interacting with the Datastores
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallDatastoreTools.sh [options]
#:              InstallDatastoreTools.sh [-h|--help]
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

install_s3_cmd_script="${BUILD_HOME}/installation/InstallS3CMD.sh"
install_s5_cmd_script="${BUILD_HOME}/installation/InstallS5CMD.sh"
install_r_clone_script="${BUILD_HOME}/installation/InstallRClone.sh"

if [ "$1" != "" ]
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

if [ "$(${GREP} "^DATASTORETOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} s3cmd)" != "" ]
then
	"${install_s3_cmd_script}" ${buildos}
elif [ "$(${GREP} "^DATASTORETOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} s5cmd)" != "" ]
then
	"${install_s5_cmd_script}" ${buildos}
elif [ "$(${GREP} "^DATASTORETOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} rclone)" != "" ]
then
	"${install_r_clone_script}" ${buildos}
fi
