#!/bin/sh
#: Name:        AdjustDBaaSFirewall.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (AdjustDBaaSFirewall.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       AdjustDBaaSFirewall.sh [options]
#:              AdjustDBaaSFirewall.sh [-h|--help]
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

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

status () {
	"${log_status_messages_script}" "${1}"
}

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

DATABASE_DBaaS_INSTALLATION_TYPE="$("${get_variable_value_script}" DATABASE_DBaaS_INSTALLATION_TYPE)"
VPC_IP_RANGE="$("${get_variable_value_script}" VPC_IP_RANGE)"

cluster_name="$(${ECHO} ${DATABASE_DBaaS_INSTALLATION_TYPE} | ${AWK} -F':' '{print $8}')"

cluster_id="$(/usr/local/bin/doctl database list -o json | ${JQ} -r '.[] | select (.name == "'${cluster_name}'").id')"
if [ "$?" != "0" ]
then
	status "Failed to get the cluster ID"
	exit 1
fi

/usr/local/bin/doctl databases firewalls replace ${cluster_id} --rule ip_addr:${VPC_IP_RANGE}
if [ "$?" != "0" ]
then
	status "Failed to set allowed ip addresses for DBaaS"
	exit 1
fi
