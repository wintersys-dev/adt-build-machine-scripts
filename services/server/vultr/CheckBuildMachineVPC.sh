#!/bin/sh
#: Name:        CheckBuildMachineVPC.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (CheckBuildMachineVPC.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       CheckBuildMachineVPC.sh [options]
#:              CheckBuildMachineVPC.sh [-h|--help]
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

get_server_name_script="${BUILD_HOME}/services/server/GetServerName.sh"
get_server_private_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPrivateIPAddresses.sh"

if [ -z "${1}" ]
then
	status "Error: buildmachine IP argument are required."
	status "Usage: $0 <buildmachine_ip>"
	exit 1
fi

buildmachine_ip="${1}"

server_name="$("${get_server_name_script}" ${buildmachine_ip})"
#if ( [ "${server_name}" = "" ] )
#then
#server_name="NOT_SET"
#fi
"${get_server_private_ip_addresses_script}" ${server_name}
