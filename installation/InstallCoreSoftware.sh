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
update_and_upgrade_script="${BUILD_HOME}/installation/UpdateAndUpgrade.sh"
install_datastore_tools_script="${BUILD_HOME}/installation/InstallDatastoreTools.sh"
is_hardcore_build_script="${BUILD_HOME}/helpers/services/IsHardcoreBuild.sh"
install_firewall_script="${BUILD_HOME}/installation/InstallFirewall.sh"
initialise_firewall_script="${BUILD_HOME}/services/security/firewall/InitialiseFirewall.sh"
install_figlet_script="${BUILD_HOME}/installation/InstallFiglet.sh"
install_go_script="${BUILD_HOME}/installation/InstallGo.sh"
install_curl_script="${BUILD_HOME}/installation/InstallCurl.sh"
install_whois_script="${BUILD_HOME}/installation/InstallWhois.sh"
install_jq_script="${BUILD_HOME}/installation/InstallJQ.sh"
install_ruby_script="${BUILD_HOME}/installation/InstallRuby.sh"
install_ssh_pass_script="${BUILD_HOME}/installation/InstallSSHPass.sh"
install_sudo_script="${BUILD_HOME}/installation/InstallSudo.sh"
install_cron_script="${BUILD_HOME}/installation/InstallCron.sh"
install_ip_calc_script="${BUILD_HOME}/installation/InstallIPCalc.sh"
install_email_utils_script="${BUILD_HOME}/installation/InstallEmailUtils.sh"
install_virus_scanner_script="${BUILD_HOME}/installation/InstallVirusScanner.sh"
install_text_browser_script="${BUILD_HOME}/installation/InstallTextBrowser.sh"

status () {
        "${log_initial_status_messages_script}" "${1}"
}

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
        "${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
        exit 0
fi

buildos="${1}"

if [ "$(${AWK} -F= '/^NAME/{print $2}' /etc/os-release | "${GREP}" "Ubuntu")" != "" ]
then
        if [ ! -f /root/UPDATEDSOFTWARE ]
        then
                status "Performing software update....."
                "${remove_unattended_upgrades_script}" "ubuntu"
                "${initial_update_script}" "ubuntu"
        else
                "${remove_unattended_upgrades_script}" "ubuntu"
                "${update_and_upgrade_script}" "ubuntu"
        fi
fi

if [ "$(${AWK} -F= '/^NAME/{print $2}' /etc/os-release | "${GREP}" "Debian")" != "" ]
then
        if [ ! -f /root/UPDATEDSOFTWARE ]
        then
                status "Performing software update....."
                "${initial_update_script}" "debian"
        else
                "${update_and_upgrade_script}" "debian"
        fi
fi

if [ ! -f /root/DATASTORETOOL_INSTALLED ] &&  [ "${buildos}" = "ubuntu" ]
then
        status "Installing/Updating Datastore tools"
        "${install_datastore_tools_script}" "ubuntu"
        ${BUILD_HOME}/initialisation/InitialiseDatastoreConfig.sh
        "${TOUCH}" /root/DATASTORETOOL_INSTALLED
elif [ ! -f /root/DATASTORETOOL_INSTALLED ] && [ "${buildos}" = "debian" ]
then
        status "Installing/Updating Datastore tools"
        "${install_datastore_tools_script}" "debian"
        ${BUILD_HOME}/initialisation/InitialiseDatastoreConfig.sh
        "${TOUCH}" /root/DATASTORETOOL_INSTALLED
fi

if [ ! -f /root/UPDATEDSOFTWARE ] || [ "$(${FIND} ~/UPDATEDSOFTWARE -mmin +1440 -print)" != "" ]
then
        if [ ! -d /root/logs ]
        then
                "${MKDIR}" /root/logs
        fi

        upgrade_log="/root/logs/upgrade_out-$(${DATE} | ${SED} 's/ //g')"

        if [ "$("${is_hardcore_build_script}")" != "1" ]
        then
                status "##################################################################################################"
                status "I am about to make software changes on this machine. If you are OK with that, please press <enter>"
                status "##################################################################################################"
                read x
        fi

        ${BUILD_HOME}/installation/INSTALL_PACKAGES.sh --bucket "software-cache" >>${upgrade_log} 2>&1

        "${TOUCH}" /root/UPDATEDSOFTWARE
fi
