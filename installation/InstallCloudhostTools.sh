#!/bin/sh
#: Name:        InstallCloudhostTools.sh
#: Purpose:     This script will install the cloudhost tools for the provider you have
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallCloudhostTools.sh [options]
#:              InstallCloudhostTools.sh [-h|--help]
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

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
install_doctl_script="${BUILD_HOME}/installation/InstallDoctl.sh"
install_exo_script="${BUILD_HOME}/installation/InstallExo.sh"
install_linode_cli_script="${BUILD_HOME}/installation/InstallLinodeCLI.sh"
install_sudo_script="${BUILD_HOME}/installation/InstallSudo.sh"
install_vultr_cli_script="${BUILD_HOME}/installation/InstallVultrCLI.sh"

cloudhost="${1}"
buildos="${2}"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

status () {
	"${log_status_messages_script}" "${1}"
}

if [ "${cloudhost}" = "digitalocean" ]
then
	status "Installing/Updating Digital Ocean cloudhost cli tool (doctl)"
	"${install_doctl_script}" "${buildos}"
fi

if [ "${cloudhost}" = "exoscale" ]
then
	status "Installing/Updating Exoscale cloudhost cli tool (exo)"
	"${install_exo_script}" "${buildos}"
fi

if [ "${cloudhost}" = "linode" ] && [ "$(${GREP} "^ORCHESTRATION_TOOL:cli*" ${BUILD_HOME}/configuration/software.dat)" != "" ]
then
	status "Installing/Updating Linode cloudhost cli tool (linode-cli)"
	"${install_linode_cli_script}" "${buildos}"
fi

if [ "${cloudhost}" = "vultr" ]
then
	status "Installing/Updating Vultr cloudhost cli tool (vultr-cli)"
	"${install_sudo_script}" "${buildos}"
	"${install_vultr_cli_script}" "${buildos}"
fi
