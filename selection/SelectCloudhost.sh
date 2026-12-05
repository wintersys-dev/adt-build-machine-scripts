#!/bin/sh
#: Name:        SelectCloudhost.sh
#: Purpose:     This will override and overwrite any setting that you have for CLOUDHOST in your template
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       SelectCloudhost.sh [options]
#:              SelectCloudhost.sh [-h|--help]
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

log_initial_status_messages_script="${BUILD_HOME}/helpers/services/LogInitialStatusMessages.sh"
install_cloudhost_tools_script="${BUILD_HOME}/installation/InstallCloudhostTools.sh"

status () {
	"${log_initial_status_messages_script}" "${1}"
}

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

buildos="${1}"

status "####################################################################################"
status "Please tell me which of the supported cloudhosts you are deploying to"
status " 1. Digital Ocean (www.digitalocean.com)"
status " 2. Exoscale (www.exoscale.com)"
status " 3. Linode (www.linode.com)"
status " 4. Vultr (www.vultr.com)"
status " Any value you give here will override and overwrite whatever you have set in your template"
status "####################################################################################"
status "You can indicate your choice by entering a number between 1 and 4"
read response

valid="0"

while [ "${valid}" = "0" ]
do
	if [ "${response}" != "0" ]
	then

		case "${response}" in
			""|*[!0-9]*)
				valid="0"
				;;
			*)
				valid="1"
				;;
		esac

		if [ "${valid}" = "0" ]
		then
			status "That was not a valid input, please try again...."
			read response
		else
			case  ${response}  in
				1)
					cloudhost="digitalocean"
					"${install_cloudhost_tools_script}" ${cloudhost} ${buildos}
					;;
				2)
					cloudhost="exoscale"
					"${install_cloudhost_tools_script}" ${cloudhost} ${buildos}
					;;
				3)
					cloudhost="linode"
					"${install_cloudhost_tools_script}" ${cloudhost} ${buildos}
					;;
				4)
					cloudhost="vultr"
					"${install_cloudhost_tools_script}" ${cloudhost} ${buildos}
					;;
				*)
			esac
		fi
	else
		status "That was not a valid input, please try again...."
		read response
	fi
done

status "Your cloudhost is set to ${cloudhost}"
"${ECHO}" "${cloudhost}" > ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST
