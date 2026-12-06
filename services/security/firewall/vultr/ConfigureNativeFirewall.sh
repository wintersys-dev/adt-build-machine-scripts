#!/bin/sh
#: Name:        ConfigureNativeFirewall.sh
#: Purpose:     This will configure the native firewall to restrict access by ip address to our infrastructure
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ConfigureNativeFirewall.sh [options]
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

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
get_build_machine_ip_script="${BUILD_HOME}/helpers/services/GetBuildMachineIP.sh"
get_proxy_dnsi_ps_script="${BUILD_HOME}/services/dns/GetProxyDNSIPs.sh"

vultr_firewall_rules ()
{
	firewall_id="${1}"
	firewall_ports="${2}"

	for firewall_port_token in ${firewall_ports}
	do
		if [ "$(${ECHO} ${firewall_port_token} | ${AWK} -F'|' '{print $2}')" = "ipv4" ]
		then
			port="$(${ECHO} ${firewall_port_token} | ${AWK} -F'|' '{print $1}')"
			ip_address="$(${ECHO} ${firewall_port_token} | ${AWK} -F'|' '{print $3}')"

			if [ "$(${IPCALC} ${ip_address} | ${GREP} "INVALID")"  = "" ]
			then
				"${VULTR}" firewall rule create ${firewall_id} --protocol=tcp --port=${port} --size=32 --ip-type=v4 --subnet=${ip_address}
				"${VULTR}" firewall rule create ${firewall_id} --protocol=udp --port=${port} --size=32 --ip-type=v4 --subnet=${ip_address}
			fi
		fi
	done
}

firewall_name="${1}"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

ACTIVE_FIREWALLS="$("${get_variable_value_script}" ACTIVE_FIREWALLS)"
CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"
AUTHENTICATOR_TYPE="$("${get_variable_value_script}" AUTHENTICATOR_TYPE)"
VPC_IP_RANGE="$("${get_variable_value_script}" VPC_IP_RANGE)"
NO_REVERSE_PROXIES="$("${get_variable_value_script}" NO_REVERSE_PROXIES)"
REGION="$("${get_variable_value_script}" REGION)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
build_machine_ip="$("${get_build_machine_ip_script}")"

if [ -f ${BUILD_HOME}/configuration/firewall.dat ]
then
	authenticator_firewall_ports="$(${GREP} "^AUTHENTICATORPORTS" ${BUILD_HOME}/configuration/firewall.dat | ${AWK} -F':' '{print $2}')"
	autoscaler_firewall_ports="$(${GREP} "^AUTOSCALERPORTS" ${BUILD_HOME}/configuration/firewall.dat | ${AWK} -F':' '{print $2}')"
	reverseproxy_firewall_ports="$(${GREP} "^REVERSEPROXYPORTS" ${BUILD_HOME}/configuration/firewall.dat | ${AWK} -F':' '{print $2}')"
	webserver_firewall_ports="$(${GREP} "^WEBSERVERPORTS" ${BUILD_HOME}/configuration/firewall.dat | ${AWK} -F':' '{print $2}')"
	database_firewall_ports="$(${GREP} "^DATABASEPORTS" ${BUILD_HOME}/configuration/firewall.dat | ${AWK} -F':' '{print $2}')"
fi

if [ "${firewall_name}" = "adt-authenticator" ]
then
	all_dns_proxy_ips="$("${get_proxy_dnsi_ps_script}" "yes")"
else
	all_dns_proxy_ips="$("${get_proxy_dnsi_ps_script}" "no")"
fi

firewall_id="$(${VULTR} firewall group list -o json | ${JQ} -r '.firewall_groups[] | select (.description == "'${firewall_name}'-'${BUILD_IDENTIFIER}'").id')"

if [ "${firewall_id}" = "" ]
then
	firewall_id="$(${VULTR} firewall group create -o json | ${JQ} -r '.firewall_group.id')"
	"${VULTR}" firewall group update ${firewall_id} --description "${firewall_name}-${BUILD_IDENTIFIER}"
else
	rules="$(${VULTR} firewall rule list ${firewall_id} -o json | ${JQ} -r '.firewall_rules[].id')"
	for rule in ${rules}
	do
		"${VULTR}" firewall rule delete ${firewall_id} ${rule}
	done
fi

if [ "${firewall_name}" = "adt-authenticator" ]
then
	vultr_firewall_rules "${firewall_id}" "${authenticator_firewall_ports}"

	all_dns_proxy_ips="$(${ECHO} ${all_dns_proxy_ips} | ${SED} 's/,/ /g' | "${SED}" 's/^"//g' | "${SED}" 's/"$//g')"

	#if ( [ "${all_dns_proxy_ips}" = "" ] )
	#then
	#		/usr/bin/vultr firewall rule create ${firewall_id} --protocol=tcp --port=443--size=32 --ip-type=v4 --subnet=0.0.0.0/0
	#	else
	if [ "$(${GREP} "^AUTHENTICATORPORTS:" ${BUILD_HOME}/configuration/firewall.dat | ${GREP} cloudflare)" != "" ] && [ "${all_dns_proxy_ips}" != "" ]
	then
		"${VULTR}" firewall rule create ${firewall_id} --protocol=tcp --port=443 --size=32 --ip-type=v4  --source=cloudflare --subnet=10.0.0.0/8
		"${VULTR}" firewall rule create ${firewall_id} --protocol=udp --port=443 --size=32 --ip-type=v4  --source=cloudflare --subnet=10.0.0.0/8
	fi

	"${VULTR}" firewall rule create ${firewall_id} --protocol=icmp --size=32 --ip-type=v4 --subnet=0.0.0.0/0

	if [ "${BUILD_MACHINE_VPC}" = "0" ]
	then
		"${VULTR}" firewall rule create ${firewall_id} --protocol=tcp --port=${SSH_PORT} --size=32 --ip-type=v4 --subnet=${build_machine_ip}/32
	fi
fi

if [ "${firewall_name}" = "adt-autoscaler" ]
then
	vultr_firewall_rules "${firewall_id}" "${autoscaler_firewall_ports}"
	"${VULTR}" firewall rule create ${firewall_id} --protocol=icmp --size=32 --ip-type=v4 --subnet=0.0.0.0/0

	if [ "${BUILD_MACHINE_VPC}" = "0" ]
	then
		"${VULTR}" firewall rule create ${firewall_id} --protocol=tcp --port=${SSH_PORT} --size=32 --ip-type=v4 --subnet=${build_machine_ip}/32
	fi
fi

if [ "${firewall_name}" = "adt-reverseproxy" ]
then
	vultr_firewall_rules "${firewall_id}" "${reverseproxy_firewall_ports}"

	if [ "${AUTHENTICATOR_TYPE}" = "wire-guard" ]
	then
		secure_port="$((SSH_PORT + 1))"
		"${VULTR}" firewall rule create ${firewall_id} --protocol=udp --port=${secure_port} --size=32 --ip-type=v4 --subnet=0.0.0.0/0
		"${VULTR}" firewall rule create ${firewall_id} --protocol=tcp --port=${secure_port}--size=32 --ip-type=v4 --subnet=0.0.0.0/0
	else
		all_dns_proxy_ips="$(${ECHO} ${all_dns_proxy_ips} | ${SED} 's/,/ /g' | "${SED}" 's/^"//g' | "${SED}" 's/"$//g')"
		#	if ( [ "${all_dns_proxy_ips}" = "" ] )
		#	then
		#			/usr/bin/vultr firewall rule create ${firewall_id} --protocol=tcp --port=443--size=32 --ip-type=v4 --subnet=0.0.0.0/0
		#		else
		if [ "$(${GREP} "^REVERSEPROXYPORTS:" ${BUILD_HOME}/configuration/firewall.dat | ${GREP} cloudflare)" != "" ] && [ "${all_dns_proxy_ips}" != "" ]
		then
			"${VULTR}" firewall rule create ${firewall_id} --protocol=tcp --port=443 --size=32 --ip-type=v4  --source=cloudflare --subnet=10.0.0.0/8
			"${VULTR}" firewall rule create ${firewall_id} --protocol=udp --port=443 --size=32 --ip-type=v4  --source=cloudflare --subnet=10.0.0.0/8
		fi

		"${VULTR}" firewall rule create ${firewall_id} --protocol=icmp --size=32 --ip-type=v4 --subnet=0.0.0.0/0

		if [ "${BUILD_MACHINE_VPC}" = "0" ]
		then
			"${VULTR}" firewall rule create ${firewall_id} --protocol=tcp --port=${SSH_PORT} --size=32 --ip-type=v4 --subnet=${build_machine_ip}/32
			if [ "${NO_REVERSE_PROXIES}" != "0" ]
			then
				"${VULTR}" firewall rule create ${firewall_id} --protocol=tcp --port=443 --size=32 --ip-type=v4 --subnet=${build_machine_ip}/32
			fi
		fi
	fi
fi

if [ "${firewall_name}" = "adt-webserver" ]
then
	vultr_firewall_rules "${firewall_id}" "${webserver_firewall_ports}"

	if [ "${NO_REVERSE_PROXIES}" = "0" ]
	then
		all_dns_proxy_ips="$(${ECHO} ${all_dns_proxy_ips} | ${SED} 's/,/ /g' | "${SED}" 's/^"//g' | "${SED}" 's/"$//g')"
		#	if ( [ "${all_dns_proxy_ips}" = "" ] )
		#		then
		#			/usr/bin/vultr firewall rule create ${firewall_id} --protocol=tcp --port=443--size=32 --ip-type=v4 --subnet=0.0.0.0/0
		#		else
		if [ "$(${GREP} "^WEBSERVERPORTS:" ${BUILD_HOME}/configuration/firewall.dat | ${GREP} cloudflare)" != "" ] && [ "${all_dns_proxy_ips}" != "" ]
		then
			"${VULTR}" firewall rule create ${firewall_id} --protocol=tcp --port=443 --size=32 --ip-type=v4  --source=cloudflare --subnet=10.0.0.0/8
			"${VULTR}" firewall rule create ${firewall_id} --protocol=udp --port=443 --size=32 --ip-type=v4  --source=cloudflare --subnet=10.0.0.0/8
		fi

		"${VULTR}" firewall rule create ${firewall_id} --protocol=icmp --size=32 --ip-type=v4 --subnet=0.0.0.0/0

		if [ "${BUILD_MACHINE_VPC}" = "0" ]
		then
			"${VULTR}" firewall rule create ${firewall_id} --protocol=tcp --port=${SSH_PORT} --size=32 --ip-type=v4 --subnet=${build_machine_ip}/32
			if [ "${NO_REVERSE_PROXIES}" != "0" ]
			then
				"${VULTR}" firewall rule create ${firewall_id} --protocol=tcp --port=443 --size=32 --ip-type=v4 --subnet=${build_machine_ip}/32
			fi
		fi
	fi
fi

if [ "${firewall_name}" = "adt-database" ]
then
	vultr_firewall_rules "${firewall_id}" "${database_firewall_ports}"
	"${VULTR}" firewall rule create ${firewall_id} --protocol=icmp --size=32 --ip-type=v4 --subnet=0.0.0.0/0

	if [ "${BUILD_MACHINE_VPC}" = "0" ]
	then
		"${VULTR}" firewall rule create ${firewall_id} --protocol=tcp --port=${SSH_PORT} --size=32 --ip-type=v4 --subnet=${build_machine_ip}/32
	fi
fi

"${ECHO}" "ADT_FIREWALL_ID:${firewall_id}"
