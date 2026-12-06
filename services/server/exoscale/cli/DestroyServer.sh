#!/bin/sh
#: Name:        DestroyServer.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (DestroyServer.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DestroyServer.sh [options]
#:              DestroyServer.sh [-h|--help]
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

server_ip="${1}"

zone="$(${CAT} ${BUILD_HOME}/runtime/${cloudhost}/${BUILD_IDENTIFIER}/CURRENTREGION)"
server_name="$(${EXO} compute private-network show adt_private_net_${zone} --zone ${zone} -O json | ${JQ} -r '.leases[] | select(.ip_address=="'${server_ip}'") | .instance')"
if [ "${server_name}" != "" ]
then
	server_ip="$(${EXO} compute instance list --zone ${zone} -O json | ${JQ} -r '.[] | select (.name =="'${server_name}'").ip_address')"
fi
server_to_delete="$("${get_server_name_script}" ${server_ip})"
"${ECHO}" "Y" | "${EXO}" compute instance delete ${server_to_delete} --zone ${zone}
