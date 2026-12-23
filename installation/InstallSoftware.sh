#!/bin/sh
#: Name:        InstallSoftware.sh
#: Purpose:     This will install all software on the build machine. If you add new software that
#: Author:      Peter Winter
#: Date:        16/12/2026 
#: Version:     1.0
#:
#: Usage:       InstallSoftware.sh [options]
#:              InstallSoftware.sh [-h|--help]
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

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
        "${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
        exit 0
fi

if [ ! -d /root/logs ]
then
        "${MKDIR}" /root/logs
fi

upgrade_log="/root/logs/upgrade_out-$(${DATE} | ${SED} 's/ //g')"
"${ECHO}" "INSTALLING BASE SOFTWARE, status of the upgrade process is located at ${upgrade_log}" 
"${ECHO}" "THIS WILL TAKE A FEW MINUTES, PLEASE WAIT"
"${YES}" | "${DPKG}" --configure -a
DEBIAN_FRONTEND=noninteractive "${APT_GET}" update -y -qq
DEBIAN_FRONTEND=noninteractive "${APT_GET}" install -y -qq nala eatmydata  >>${upgrade_log} 2>&1

if [ "$(${GREP} "^FIREWALL:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $2}')" = "ufw" ]
then
        ${BUILD_HOME}/installation/InstallUFW.sh
elif [ "$(${GREP} "^FIREWALL:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $2}')" = "iptables" ]
then
        ${BUILD_HOME}/installation/InstallIPTables.sh
fi

DEBIAN_FRONTEND=noninteractive "${EAT_MY_DATA}" "${NALA}" install -y --no-install-recommends curl jq apt-utils psmisc s3cmd rclone jq python3 python3-venv python3-pip >>${upgrade_log} 2>&1
${BUILD_HOME}/installation/InstallS5CMD.sh >>${upgrade_log} 2>&1
${BUILD_HOME}/services/datastore/InitialiseDatastoreConfig.sh >>${upgrade_log} 2>&1 
${BUILD_HOME}/installation/InstallBaseSoftwarePackages.sh >>${upgrade_log} 2>&1 
