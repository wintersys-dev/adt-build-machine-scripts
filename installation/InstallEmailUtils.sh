#!/bin/sh
#: Name:        InstallEmailUtils.sh
#: Purpose:     Install the email utilities
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallEmailUtils.sh [options]
#:              InstallEmailUtils.sh [-h|--help]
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

install_send_email_script="${BUILD_HOME}/installation/InstallSendEmail.sh"
install_ssmtp_script="${BUILD_HOME}/installation/InstallSSMTP.sh"

if [ "$1" != "" ]
then
	buildos="${1}"
fi

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

if [ "$(${GREP} "^EMAILUTIL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} sendemail)" != "" ]
then
	"${install_send_email_script}" ${buildos}
fi

if [ "$(${GREP} "^EMAILUTIL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} ssmtp)" != "" ]
then
	"${install_ssmtp_script}" ${buildos}
fi
