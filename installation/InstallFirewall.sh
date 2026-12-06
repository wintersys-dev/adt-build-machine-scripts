#!/bin/sh
#: Name:        InstallFirewall.sh
#: Purpose:     This script will install the firewall
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallFirewall.sh [options]
#:              InstallFirewall.sh [-h|--help]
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

install_ufw_script="${BUILD_HOME}/installation/InstallUFW.sh"
install_ip_tables_script="${BUILD_HOME}/installation/InstallIPTables.sh"
install_fail2_ban_script="${BUILD_HOME}/installation/InstallFail2Ban.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

firewall=""
if [ "$(${GREP} "^FIREWALL:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $2}')" = "ufw" ]
then
	firewall="ufw"
elif [ "$(${GREP} "^FIREWALL:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $2}')" = "iptables" ]
then
	firewall="iptables"
fi

if [ "${firewall}" = "ufw" ]
then
	"${install_ufw_script}" ${1}
	"${ECHO}" "1"
elif [ "${firewall}" = "iptables" ]
then
	"${install_ip_tables_script}" ${1}
	"${ECHO}" "1"
fi

"${install_fail2_ban_script}" ${1}
