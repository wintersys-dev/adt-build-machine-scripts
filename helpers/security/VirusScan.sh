#!/bin/sh
#: Name:        VirusScan.sh
#: Purpose:     This script will scan your filesystem for viruses this can help protect
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       VirusScan.sh [options]
#:              VirusScan.sh [-h|--help]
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

send_email_script="${BUILD_HOME}/services/email/SendEmail.sh"

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

"${FRESHCLAM}"

if [ "$?" != "0" ]
then
	"${send_email_script}" "TROUBLE UPDATING VIRUS DATABASE" "Failed to update the virus database successfully" "ERROR"
fi

if [ ! -d ${BUILD_HOME}/runtime/virus_report ]
then
	"${MKDIR}" -p ${BUILD_HOME}/runtime/virus_report
fi

if [ "$(${GREP} "^VIRUSSCANNER:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} clamav)" != "" ]
then
	"${CLAMSCAN}" --max-filesize=2000M --max-scansize=2000M --recursive=yes --infected /var /home /tmp  > ${BUILD_HOME}/runtime/virus_report/latest.log  2>/dev/null
fi

if [ ! -f ${BUILD_HOME}/runtime/virus_report/latest.log ] || [ "$(${FIND} ${BUILD_HOME}/runtime/virus_report/virus_report/latest.log -cmin -5)" = "" ]
then
	"${send_email_script}" "TROUBLE PERFORMING PRODUCING VIRUS SCAN REPORT" "Failed to perform virus scan correctly" "ERROR"
else
	message="$(${CAT} ${BUILD_HOME}/runtime/virus_report/latest.log  | ${GREP} "Infected files")"
	machine="$(${HOSTNAME})"
	message="\n\n$(${CAT} ${BUILD_HOME}/runtime/virus_report/latest.log) \n on machine ${machine}"

	"${send_email_script}" "VIRUS SCAN REPORT FOR ${machine}" "${message}" "MANDATORY"
fi
