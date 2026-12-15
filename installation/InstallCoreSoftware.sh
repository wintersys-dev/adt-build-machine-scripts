#!/bin/sh
#: Name:        InstallCoreSoftware.sh
#: Purpose:     This will install all software on the build machine. If you add new software that
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallCoreSoftware.sh [options]
#:              InstallCoreSoftware.sh [-h|--help]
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
#set -x
set -e

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

log_initial_status_messages_script="${BUILD_HOME}/helpers/services/LogInitialStatusMessages.sh"
remove_unattended_upgrades_script="${BUILD_HOME}/installation/RemoveUnattendedUpgrades.sh"
initial_update_script="${BUILD_HOME}/installation/InitialUpdate.sh"
install_datastore_tools_script="${BUILD_HOME}/installation/InstallDatastoreTools.sh"

status () {
        "${log_initial_status_messages_script}" "${1}"
}

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
        "${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
        exit 0
fi

buildos="${1}"

if [ ! -f /root/UPDATEDSOFTWARE ]
then
        status "Performing software update....."
        "${remove_unattended_upgrades_script}" "${buildos}"
        "${initial_update_script}" "${buildos}"
fi

if [ ! -f /root/DATASTORETOOL_INSTALLED ] 
then
        status "Installing/Updating Datastore tools"
        "${install_datastore_tools_script}" "${buildos}"
        "${TOUCH}" /root/DATASTORETOOL_INSTALLED
fi

if [ ! -f /root/UPDATEDSOFTWARE ] || [ "$(${FIND} ~/UPDATEDSOFTWARE -mmin +1440 -print)" != "" ]
then
        if [ ! -d /root/logs ]
        then
                "${MKDIR}" /root/logs
        fi

        upgrade_log="/root/logs/upgrade_out-$(${DATE} | ${SED} 's/ //g')"

        ${BUILD_HOME}/installation/install.sh >>${upgrade_log} 2>&1

        "${TOUCH}" /root/UPDATEDSOFTWARE
fi
