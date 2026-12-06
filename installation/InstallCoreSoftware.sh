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
	"${TOUCH}" /root/DATASTORETOOL_INSTALLED
elif [ ! -f /root/DATASTORETOOL_INSTALLED ] && [ "${buildos}" = "debian" ]
then
	status "Installing/Updating Datastore tools"
	"${install_datastore_tools_script}" "debian"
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

	if [ "$(${AWK} -F= '/^NAME/{print $2}' /etc/os-release | "${GREP}" "Ubuntu")" != "" ]
	then
		status "Installing Firewall"
		"${install_firewall_script}" "ubuntu"
		status "Initialising Firewall"
		"${initialise_firewall_script}" "ubuntu"
		status "Installing/Updating Figlet"
		"${install_figlet_script}" "ubuntu"
		status "Installing/Updating go"
		"${install_go_script}" "ubuntu"
		status "Installing/Updating curl"
		"${install_curl_script}" "ubuntu"
		status "Installing/Updating whois"
		"${install_whois_script}" "ubuntu"
		status "Installing/Updating JQ"
		"${install_jq_script}" "ubuntu"
		#	status "Installing/Updating Ansible"
		#		${BUILD_HOME}/installation/InstallAnsible.sh "ubuntu" >>${upgrade_log} 2>&1
		status "Installing/Updating Ruby"
		"${install_ruby_script}" "ubuntu"
		status "Installing/Updating SSHPass"
		"${install_ssh_pass_script}" "ubuntu"
		status "Installing/Updating Sudo"
		"${install_sudo_script}" "ubuntu"
		status "Installing/Updating Cron"
		"${install_cron_script}" "ubuntu"
		status "Installing/Updating IpCalc"
		"${install_ip_calc_script}" "ubuntu"
		status "Installing/Updating Email Utilities"
		"${install_email_utils_script}" "ubuntu"
		status "Installing/Updating Virus Scanner"
		"${install_virus_scanner_script}" "ubuntu"
		status "Installing/Updating Text Browser"
		"${install_text_browser_script}" "ubuntu"
		"${TOUCH}" ${BUILD_HOME}/runtime/EXUPDATEDSOFTWARE
	elif [ "$(${AWK} -F= '/^NAME/{print $2}' /etc/os-release | "${GREP}" "Debian")" != "" ]
	then
		status "Installing Firewall"
		"${install_firewall_script}" "debian"
		status "Initialising Firewall"
		"${initialise_firewall_script}" "debian"
		status "Installing/Updating Figlet"
		"${install_figlet_script}" "debian"
		status "Installing/Updating go"
		"${install_go_script}" "debian"
		status "Installing/Updating curl"
		"${install_curl_script}" "debian"
		status "Installing/Updating whois"
		"${install_whois_script}" "ubuntu"
		status "Installing/Updating JQ"
		"${install_jq_script}" "debian"
		#	status "Installing/Updating Ansible"
		#	${BUILD_HOME}/installation/InstallAnsible.sh "debian" >>${upgrade_log} 2>&1
		status "Installing/Updating Ruby"
		"${install_ruby_script}" "debian"
		status "Installing/Updating SSHPass"
		"${install_ssh_pass_script}" "debian"
		status "Installing/Updating Sudo"
		"${install_sudo_script}" "debian"
		status "Installing/Updating Cron"
		"${install_cron_script}" "debian"
		status "Installing/Updating IpCalc"
		"${install_ip_calc_script}" "debian"
		status "Installing/Updating Email Utilities"
		"${install_email_utils_script}" "debian"
		status "Installing/Updating Virus Scanner"
		"${install_virus_scanner_script}" "debian"
		status "Installing/Updating Text Browser"
		"${install_text_browser_script}" "debian"
		"${TOUCH}" ${BUILD_HOME}/runtime/EXUPDATEDSOFTWARE
	fi
	"${TOUCH}" /root/UPDATEDSOFTWARE
fi
