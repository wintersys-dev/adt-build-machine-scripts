#!/bin/sh
#: Name:        GetServerPublicIPAddressByIP.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (GetServerPublicIPAddressByIP.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       GetServerPublicIPAddressByIP.sh [options]
#:              GetServerPublicIPAddressByIP.sh [-h|--help]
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

ip="${1}"

#vpc_id="$(/usr/bin/vultr vpc2 list -o json | /usr/bin/jq -r '.vpcs[] | select (.description == "adt-vpc").id')"
#id="$(/usr/bin/vultr vpc2 nodes list ${vpc_id} -o json | /usr/bin/jq -r '.nodes[] | select (.ip_address == "'${ip}'").id')"
#/usr/bin/vultr instance get ${id} -o json | /usr/bin/jq -r '.instance.main_ip'
ids="$(${VULTR} instance list -o json | ${JQ} -r '.instances[] | .id')"
for id in ${ids}
do
	if [ "$(${VULTR} instance ipv4 list ${id} -o json | ${JQ} -r '.ipv4s[] | select (.ip == "'${ip}'")')" != "" ]
	then
		machine_id="${id}"
	fi
done
"${VULTR}" instance list ${machine_id} -o json | "${JQ}" -r '.instances[].main_ip'
