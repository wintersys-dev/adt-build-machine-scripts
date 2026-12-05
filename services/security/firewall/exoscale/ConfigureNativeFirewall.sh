#!/bin/sh
#: Name:        ConfigureNativeFirewall.sh
#: Purpose:     This will configure the native firewall to restrict access by ip address to our infrastructure
#:              according to what our configuration needs are. Sometimes machines are only accessible through the VPC they
#:              are in and sometimes they have to be accessible across the internet. The policy is designed to keep access
#:              to the machines as strict and as limited as possible.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ConfigureNativeFirewall.sh <firewall_name>
#:              ConfigureNativeFirewall.sh [-h|--help]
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
#set -x

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
get_build_machine_ip_script="${BUILD_HOME}/helpers/services/GetBuildMachineIP.sh"
get_proxy_dnsi_ps_script="${BUILD_HOME}/services/dns/GetProxyDNSIPs.sh"

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

exoscale_firewall_rules ()
{
	firewall_name="${1}"
	firewall_ports="${2}"

	for firewall_port_token in ${firewall_ports}
	do
		if [ "$("${ECHO}" "${firewall_port_token}" | "${AWK}" -F'|' '{print $2}')" = "ipv4" ]
		then
			port="$("${ECHO}" "${firewall_port_token}" | "${AWK}" -F'|' '{print $1}')"
			ip_address="$("${ECHO}" "${firewall_port_token}" | "${AWK}" -F'|' '{print $3}')"

			if [ "$("${IPCALC}" "${ip_address}" | "${GREP}" "INVALID")" = "" ]
			then
				"${EXO}" compute security-group rule add "${firewall_name}-${BUILD_IDENTIFIER}" --protocol tcp --network "${ip_address}" --port "${port}" &
				"${EXO}" compute security-group rule add "${firewall_name}-${BUILD_IDENTIFIER}" --protocol udp --network "${ip_address}" --port "${port}" &
			fi
		fi
	done
}

firewall_name="${1}"

ACTIVE_FIREWALLS="$("${get_variable_value_script}" ACTIVE_FIREWALLS)"
CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"
AUTHENTICATOR_TYPE="$("${get_variable_value_script}" AUTHENTICATOR_TYPE)"
VPC_IP_RANGE="$("${get_variable_value_script}" VPC_IP_RANGE)"
NO_REVERSE_PROXIES="$("${get_variable_value_script}" NO_REVERSE_PROXIES)"
REGION="$("${get_variable_value_script}" REGION)"
build_machine_ip="$("${get_build_machine_ip_script}")"

if [ -f "${BUILD_HOME}/configuration/firewall.dat" ]
then
	authenticator_firewall_ports="$("${GREP}" "^AUTHENTICATORPORTS" "${BUILD_HOME}/configuration/firewall.dat" | "${AWK}" -F':' '{print $2}')"
	autoscaler_firewall_ports="$("${GREP}" "^AUTOSCALERPORTS" "${BUILD_HOME}/configuration/firewall.dat" | "${AWK}" -F':' '{print $2}')"
	reverseproxy_firewall_ports="$("${GREP}" "^REVERSEPROXYPORTS" "${BUILD_HOME}/configuration/firewall.dat" | "${AWK}" -F':' '{print $2}')"
	webserver_firewall_ports="$("${GREP}" "^WEBSERVERPORTS" "${BUILD_HOME}/configuration/firewall.dat" | "${AWK}" -F':' '{print $2}')"
	database_firewall_ports="$("${GREP}" "^DATABASEPORTS" "${BUILD_HOME}/configuration/firewall.dat" | "${AWK}" -F':' '{print $2}')"
fi

if [ "${firewall_name}" = "adt-authenticator" ]
then
	all_dns_proxy_ips="$("${get_proxy_dnsi_ps_script}" "yes")"
else
	all_dns_proxy_ips="$("${get_proxy_dnsi_ps_script}" "no")"
fi

firewall_id="$("${EXO}" -O json compute security-group list | "${JQ}" -r '.[] | select (.name | contains ("'"${firewall_name}"'")) | select (.name | endswith ("'-"${BUILD_IDENTIFIER}"'")).id')"

if [ "${firewall_id}" = "" ]
then
	"${EXO}" compute security-group create "${firewall_name}-${BUILD_IDENTIFIER}"
else
	rules=""
	rules="$("${EXO}" compute security-group show "${firewall_id}" -O json | "${JQ}" -r '.ingress_rules[].id')"
	rules="${rules} $("${EXO}" compute security-group show "${firewall_id}" -O json | "${JQ}" -r '.egress_rules[].id')"
	pids=""
	for ruleid in ${rules}
	do
		"${YES}" | "${EXO}" compute security-group rule delete "${firewall_id}" "${ruleid}" &
		pids="${pids} $!"
	done

	for pid in ${pids}
	do
		wait "${pid}"
	done
fi
