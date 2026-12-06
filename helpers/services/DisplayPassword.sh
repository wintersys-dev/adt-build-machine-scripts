#!/bin/sh
#: Name:        DisplayPassword.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (DisplayPassword.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DisplayPassword.sh [options]
#:              DisplayPassword.sh [-h|--help]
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

if [ "${1}" != "" ] && [ "${2}" != "" ]
then
	CLOUDHOST="${1}"
	BUILD_IDENTIFIER="${2}"
else
	"${ECHO}" "Which cloudhost do you want to view logs for DigitalOcean (do), Exoscale (exo), Linode (lin) or Vultr (vul)"
	"${ECHO}" "Please type one of do, exo, lin, vul"
	read cloudhost
fi

if [ "${cloudhost}" = "do" ] || [ "${CLOUDHOST}" = "do" ]
then
	CLOUDHOST="digitalocean"
elif [ "${cloudhost}" = "exo" ] || [ "${CLOUDHOST}" = "exo" ]
then
	CLOUDHOST="exoscale"
elif [ "${cloudhost}" = "lin" ] || [ "${CLOUDHOST}" = "lin" ]
then
	CLOUDHOST="linode"
elif [ "${cloudhost}" = "vul" ] || [ "${CLOUDHOST}" = "vul" ]
then
	CLOUDHOST="vultr"
fi

if [ "${CLOUDHOST}" != "$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST)" ]
then
	"${ECHO}" "Your chosen cloudhost provider is different to your active cloudhost provider on this build machine"
	"${ECHO}" "Do you want to set your chosen cloudhost to be the active cloudhost provider (Y|y)"
	read response
	if [ "${response}" = "Y" ] || [ "${response}" = "y" ]
	then
		"${ECHO}" "${CLOUDHOST}" > ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST
	fi
fi

if [ "${BUILD_IDENTIFIER}" = "" ]
then
	"${ECHO}" "What is the build identifier you want to connect to?"
	"${ECHO}" "You have these builds to choose from: "

	"${LS}" ${BUILD_HOME}/runtime/${CLOUDHOST}

	"${ECHO}" "Please enter the name of the build of the server you wish to connect with"
	read BUILD_IDENTIFIER
fi

"${ECHO}" "The server password is:"
"${CAT}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSERPASSWORD
