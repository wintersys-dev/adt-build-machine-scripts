#!/bin/sh
#: Name:        EditTemplate.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (EditTemplate.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       EditTemplate.sh [options]
#:              EditTemplate.sh [-h|--help]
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
	template="${2}"
else
	"${ECHO}" "Which cloudhost do you want to view logs for (1)DigitalOcean, (2)Exoscale, (3)Linode or (4)Vultr"
	read response

	if [ "${response}" = "1" ]
	then
		CLOUDHOST="digitalocean"
	fi
	if [ "${response}" = "2" ]
	then
		CLOUDHOST="exoscale"
	fi
	if [ "${response}" = "3" ]
	then
		CLOUDHOST="linode"
	fi
	if [ "${response}" = "4" ]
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

	"${ECHO}" "The following templates are available, which one do you want?"
	"${LS}" ${BUILD_HOME}/templatedconfigurations/templates/${CLOUDHOST}/*tmpl | "${AWK}" -F'/' '{print $NF}'

	"${ECHO}" "Type the name of the template you want from the list above"
	read template
fi

"${VI}" ${BUILD_HOME}/templatedconfigurations/templates/${CLOUDHOST}/${template}
