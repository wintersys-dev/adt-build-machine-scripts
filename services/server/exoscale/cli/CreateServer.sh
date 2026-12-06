#!/bin/sh
#: Name:        CreateServer.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (CreateServer.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       CreateServer.sh [options]
#:              CreateServer.sh [-h|--help]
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
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
get_operating_system_version_script="${BUILD_HOME}/services/server/GetOperatingSystemVersion.sh"
set_variable_value_script="${BUILD_HOME}/helpers/services/SetVariableValue.sh"
configure_native_firewall_script="${BUILD_HOME}/services/security/firewall/ConfigureNativeFirewall.sh"

status () {
	"${log_status_messages_script}" "${1}"
}

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

server_size="${1}"
server_name="${2}"

CLOUDHOST="$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST)"
BUILD_IDENTIFIER="$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER)"

BUILDOS="$("${get_variable_value_script}" BUILDOS)"
BUILDOS_VERSION="$("${get_variable_value_script}" BUILDOS_VERSION)"
REGION="$("${get_variable_value_script}" REGION)"
DDOS_PROTECTION="$("${get_variable_value_script}" ENABLE_DDOS_PROTECTION)"
VPC_IP_RANGE="$("${get_variable_value_script}" VPC_IP_RANGE)"
VPC_NAME="$("${get_variable_value_script}" VPC_NAME)"
ACTIVE_FIREWALL="$("${get_variable_value_script}" ACTIVE_FIREWALLS)"
ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"
BUILD_FROM_SNAPSHOT="$("${get_variable_value_script}" BUILD_FROM_SNAPSHOT)"
OS_CHOICE="$("${get_operating_system_version_script}" ${CLOUDHOST} ${BUILDOS} ${BUILDOS_VERSION} | ${SED} "s/'//g")"

if [ "$(${ECHO} ${server_name} | ${GREP} -E "\-as-")" != "" ]
then

	if [ -f  ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/autoscaler.yaml ]
	then
		server_name_match="$(${GREP} "^hostname: " ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/autoscaler.yaml | ${AWK} '{print $NF}')"
		"${SED}" -i "s/XXXXAUTOSCALER_HOSTNAMEXXXX/${server_name}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/autoscaler.yaml
		"${SED}" -i "s/${server_name_match}/${server_name}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/autoscaler.yaml
		cloud_config="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/autoscaler.yaml"
	fi
elif [ "$(${ECHO} ${server_name} | ${GREP} -E "^ws-")" != "" ]
then
	if [ -f  ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/webserver.yaml ]
	then
		server_name_match="$(${ECHO} ${server_name} | ${AWK} -F'-' 'NF{NF--};1' | "${SED}" 's/ /-/g')"
		"${SED}" -i "s/XXXXWEBSERVER_HOSTNAMEXXXX/${server_name}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/webserver.yaml
		"${SED}" -i "s/${server_name_match}.*$/${server_name}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/webserver.yaml
		cloud_config="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/webserver.yaml"
	fi
elif [ "$(${ECHO} ${server_name} | ${GREP} -E "^db-")" != "" ]
then
	if [ -f  ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml ]
	then
		"${SED}" -i "s/XXXXDATABASE_HOSTNAMEXXXX/${server_name}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml
		cloud_config="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/database.yaml"
	fi
elif [ "$(${ECHO} ${server_name} | ${GREP} -E "\-auth-")" != "" ]
then
	if [ -f  ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/authenticator.yaml ]
	then
		server_name_match="$(${GREP} "^hostname: " ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/authenticator.yaml | ${AWK} '{print $NF}')"
		"${SED}" -i "s/XXXXAUTHENTICATOR_HOSTNAMEXXXX/${server_name}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/authenticator.yaml
		"${SED}" -i "s/${server_name_match}/${server_name}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/authenticator.yaml
		cloud_config="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/authenticator.yaml"
	fi
elif [ "$(${ECHO} ${server_name} | ${GREP} -E "\-rp-")" != "" ]
then
	if [ -f  ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml ]
	then
		server_name_match="$(${GREP} "^hostname: " ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml | ${AWK} '{print $NF}')"
		"${SED}" -i "s/XXXXREVERSEPROXY_HOSTNAMEXXXX/${server_name}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
		"${SED}" -i "s/${server_name_match}/${server_name}/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml
		cloud_config="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/reverseproxy.yaml"
	fi
fi

if [ "$(${ECHO} ${server_name} | ${GREP} -E "\-as-")" != "" ]
then
	machine_type="adt-autoscaler"
	if [ "${BUILD_FROM_SNAPSHOT}" = "1" ] && [ -f ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat ]
	then
		snapshot_id="$(${GREP} autoscaler ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat | ${AWK} -F':' '{print $NF}')"
		status "Deploying autoscaler machine from snapshot with ID ${snapshot_id}"
	fi
elif [ "$(${ECHO} ${server_name} | ${GREP} -E "^ws-")" != "" ]
then
	machine_type="adt-webserver"
	if [ "${BUILD_FROM_SNAPSHOT}" = "1" ] && [ -f ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat ]
	then
		snapshot_id="$(${GREP} webserver ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat | ${AWK} -F':' '{print $NF}')"
		status "Deploying webserver machine from snapshot with ID ${snapshot_id}"
		"${set_variable_value_script}" SNAPSHOT_ID=${snapshot_id}
	fi
elif [ "$(${ECHO} ${server_name} | ${GREP} -E "^db-")" != "" ]
then
	machine_type="adt-database"
	if [ "${BUILD_FROM_SNAPSHOT}" = "1" ] && [ -f ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat ]
	then
		snapshot_id="$(${GREP} database ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat | ${AWK} -F':' '{print $NF}')"
		status "Deploying database machine from snapshot with ID ${snapshot_id}"
	fi
elif [ "$(${ECHO} ${server_name} | ${GREP} -E "\-auth-")" != "" ]
then
	machine_type="adt-authenticator"
	if [ "${BUILD_FROM_SNAPSHOT}" = "1" ] && [ -f ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat ]
	then
		snapshot_id="$(${GREP} authenticator ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat | ${AWK} -F':' '{print $NF}')"
		status "Deploying authenticator machine from snapshot with ID ${snapshot_id}"
	fi
elif [ "$(${ECHO} ${server_name} | ${GREP} -E "\-rp-")" != "" ]
then
	machine_type="adt-reverseproxy"
	if [ "${BUILD_FROM_SNAPSHOT}" = "1" ] && [ -f ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat ]
	then
		snapshot_id="$(${GREP} reverseproxy ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat | ${AWK} -F':' '{print $NF}')"
		status "Deploying reverse proxy machine from snapshot with ID ${snapshot_id}"
	fi
fi

firewall_id="$("${configure_native_firewall_script}" "${machine_type}" | ${GREP} 'ADT_FIREWALL_ID:' | "${AWK}" -F':' '{print  $NF}')"

template_visibility="--template-visibility public"

if [ "${BUILD_FROM_SNAPSHOT}" = "1" ]
then
	OS_CHOICE="${snapshot_id}"
	template_visibility="--template-visibility private"
fi

user_data="--cloud-init ${cloud_config}"

firewall=""

if [ "${ACTIVE_FIREWALL}" = "2" ] || [ "${ACTIVE_FIREWALL}" = "3" ]
then
	firewall=" --security-group ${firewall_id}"
fi

"${EXO}" compute instance create ${server_name} --instance-type standard.${server_size} ${firewall} --template "${OS_CHOICE}" --zone ${REGION}  ${template_visibility} ${user_data}

if [ "$(${EXO} compute private-network list -O json | ${JQ} -r '.[] | select (.name == "adt_private_net_'${REGION}'").id')" = "" ]
then
	"${EXO}" compute private-network create adt_private_net_${REGION} --zone ${REGION} --start-ip 10.0.0.20 --end-ip 10.0.0.200 --netmask 255.255.255.0
fi
"${EXO}" compute instance private-network attach  ${server_name} adt_private_net_${REGION} --zone ${REGION}
