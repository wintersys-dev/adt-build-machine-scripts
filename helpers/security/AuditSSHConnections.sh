#!/bin/sh
#: Name:        AuditSSHConnections.sh
#: Purpose:     This script will monitor for SSH connections from unknown IPs and send
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       AuditSSHConnections.sh [options]
#:              AuditSSHConnections.sh [-h|--help]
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

list_from_datastore_script="${BUILD_HOME}/services/datastore/operations/ListFromDatastore.sh"
send_email_script="${BUILD_HOME}/services/email/SendEmail.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

if [ "$("${list_from_datastore_script}" "config" "INSTALLED_SUCCESSFULLY")" = "" ]
then
	exit
fi

ssh_client_ips="$(${PINKY} | ${AWK} '{print $NF}' | "${TAIL}" -n +2)"

if [ ! -d ${BUILD_HOME}/runtime/ssh-audit ]
then
	"${MKDIR}" -p ${BUILD_HOME}/runtime/ssh-audit
fi

"${TOUCH}" ${BUILD_HOME}/runtime/ssh-audit/audit_trail

for ssh_client_ip in ${ssh_client_ips}
do
	if [ "$(${GREP} ${ssh_client_ip} ${BUILD_HOME}/runtime/ssh-audit/audit_trail)" = "" ]
	then
		"${ECHO}" "SSH connection first initiated at $(${DATE}) from IP address ${ssh_client_ip}" > ${BUILD_HOME}/runtime/ssh-audit/audit_trail
		"${send_email_script}" "SSH CONNECTION FROM A NEW IP ADDRESS" "There has been a new connection from an unknown IP ${ssh_client_ip} to machine $(${HOSTNAME})" "ERROR"
	fi
done
