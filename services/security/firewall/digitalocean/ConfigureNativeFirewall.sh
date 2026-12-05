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

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
get_build_machine_ip_script="${BUILD_HOME}/helpers/services/GetBuildMachineIP.sh"
get_proxy_dnsi_ps_script="${BUILD_HOME}/services/dns/GetProxyDNSIPs.sh"
list_server_i_ds_script="${BUILD_HOME}/services/server/ListServerIDs.sh"

digitalocean_firewall_rules ()
{
	firewall_ports="${1}"
	firewall_rules=""
	for firewall_port_token in ${firewall_ports}
	do
		if [ "$(${ECHO} ${firewall_port_token} | ${AWK} -F'|' '{print $2}')" = "ipv4" ]
		then
			port="$(${ECHO} ${firewall_port_token} | ${AWK} -F'|' '{print $1}')"
			ip_address="$(${ECHO} ${firewall_port_token} | ${AWK} -F'|' '{print $3}')"

			if [ "$(${IPCALC} ${ip_address} | ${GREP} "INVALID")"  = "" ]
			then
				firewall_rules="${firewall_rules} protocol:tcp,ports:${port},address:${ip_address protocol:udp,ports:${port},address:${ip_address}}"
			fi
		fi
	done
	firewall_rules="$(${ECHO} ${firewall_rules} | ${SED} 's/,$//g')"
	"${ECHO}" "${firewall_rules}"
}

firewall_name="${1}"

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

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

firewall_id="$(/usr/local/bin/doctl -o json compute firewall list | ${JQ} -r '.[] | select (.name == "'${firewall_name}'-'${BUILD_IDENTIFIER}'").id')"

if [ "${firewall_id}" != "" ]
then
	/usr/local/bin/doctl compute firewall delete ${firewall_id} --force
fi

while [ "$(/usr/local/bin/doctl -o json compute firewall list | ${JQ} -r '.[] | select (.name == "'${firewall_name}'-'${BUILD_IDENTIFIER}'").id')" != "" ]
do
	"${SLEEP}" 5
done

/usr/local/bin/doctl compute firewall create --name "${firewall_name}-${BUILD_IDENTIFIER}"  --outbound-rules "protocol:tcp,ports:all,protocol:tcp,ports:all,address:0.0.0.0/0 protocol:udp,ports:all,address:0.0.0.0/0 protocol:icmp,address:0.0.0.0/0"
firewall_id="$(/usr/local/bin/doctl -o json compute firewall list | ${JQ} -r '.[] | select (.name == "'${firewall_name}'-'${BUILD_IDENTIFIER}'").id')"

firewall_rules=""

if [ "${firewall_name}" = "adt-authenticator" ]
then
	machine_identifier="auth-${REGION}-${BUILD_IDENTIFIER}"
	firewall_rules=" $(digitalocean_firewall_rules "${authenticator_firewall_ports}") "
	rule_vpc_ssh=" protocol:tcp,ports:${SSH_PORT},address:${VPC_IP_RANGE} "
	rule_icmp=" protocol:icmp,address:0.0.0.0/0 "

	rule_ssl=""
	#   if ( [ "${all_dns_proxy_ips}" = "" ] )
	#   then
	#           rule_ssl=" protocol:tcp,ports:443,address:0.0.0.0/0 "
	#  elif ( [ "${all_dns_proxy_ips}" != "" ] )

	if [ "$(${GREP} "^AUTHENTICATORPORTS:" ${BUILD_HOME}/configuration/firewall.dat | ${GREP} cloudflare)" != "" ] && [ "${all_dns_proxy_ips}" != "" ]
	then
		for ip in ${all_dns_proxy_ips}
		do
			rule_ssl="${rule_ssl} protocol:tcp,ports:443,address:${ip} protocol:udp,ports:443,address:${ip} "
		done
	fi

	rule_build_machine=""
	if [ "${BUILD_MACHINE_VPC}" = "0" ]
	then
		rule_build_machine=" protocol:tcp,ports:${SSH_PORT},address:${build_machine_ip}/32 "
	fi

	rules="${firewall_rules}${rule_vpc_ssh}${rule_icmp}${rule_build_machine}${rule_ssl}"
fi

if [ "${firewall_name}" = "adt-autoscaler" ]
then
	machine_identifier="as-${REGION}-${BUILD_IDENTIFIER}"
	firewall_rules=" $(digitalocean_firewall_rules "${autoscaler_firewall_ports}") "
	rule_vpc_ssh=" protocol:tcp,ports:${SSH_PORT},address:${VPC_IP_RANGE} "
	rule_icmp=" protocol:icmp,address:0.0.0.0/0 "

	rule_build_machine=""
	if [ "${BUILD_MACHINE_VPC}" = "0" ]
	then
		rule_build_machine=" protocol:tcp,ports:${SSH_PORT},address:${build_machine_ip}/32 "
	fi

	rules="${firewall_rules}${rule_vpc_ssh}${rule_icmp}${rule_build_machine}"

fi

if [ "${firewall_name}" = "adt-reverseproxy" ]
then
	machine_identifier="rp-${REGION}-${BUILD_IDENTIFIER}"
	firewall_rules=" $(digitalocean_firewall_rules "${reverseproxy_firewall_ports}") "
	rule_vpc_ssh=" protocol:tcp,ports:${SSH_PORT},address:${VPC_IP_RANGE} "
	rule_icmp=" protocol:icmp,address:0.0.0.0/0 "

	rule_wireguard=""
	if [ "${AUTHENTICATOR_TYPE}" = "wire-guard" ]
	then
		secure_port="$((SSH_PORT + 1))"
		rule_wireguard=" protocol:udp,ports:${secure_port},address:0.0.0.0/0  protocol:tcp,ports:${secure_port},address:0.0.0.0/0 "
	else
		#   if ( [ "${all_dns_proxy_ips}" = "" ] )
		#   then
		#           rule_ssl=" protocol:tcp,ports:443,address:0.0.0.0/0 "
		#   elif ( [ "${all_dns_proxy_ips}" != "" ] )
		if [ "$(${GREP} "^REVERSEPROXYPORTS:" ${BUILD_HOME}/configuration/firewall.dat | ${GREP} cloudflare)" != "" ] && [ "${all_dns_proxy_ips}" != "" ]
		then
			for ip in ${all_dns_proxy_ips}
			do
				rule_ssl="${rule_ssl} protocol:tcp,ports:443,address:${ip} protocol:udp,ports:443,address:${ip} "
			done
		fi
	fi

	rule_build_machine=""
	rule_build_machine_ssl=""
	if [ "${BUILD_MACHINE_VPC}" = "0" ]
	then
		rule_build_machine=" protocol:tcp,ports:${SSH_PORT},address:${build_machine_ip}/32 "
		if [ "${NO_REVERSE_PROXIES}" != "0" ]
		then
			rule_build_machine_ssl=" protocol:tcp,ports:443,address:${build_machine_ip}/32 "
		fi
	fi

	rules="${firewall_rules}${rule_vpc_ssh}${rule_icmp}${rule_wireguard}${rule_ssl}${rule_build_machine}${rule_build_machine_ssl}"

fi

if [ "${firewall_name}" = "adt-webserver" ]
then
	machine_identifier="wp-${REGION}-${BUILD_IDENTIFIER}"
	firewall_rules=" $(digitalocean_firewall_rules "${webserver_firewall_ports}") "
	rule_vpc_ssh=" protocol:tcp,ports:${SSH_PORT},address:${VPC_IP_RANGE} "
	rule_vpc_ssl=" protocol:tcp,ports:443,address:${VPC_IP_RANGE} "

	rule_icmp=" protocol:icmp,address:0.0.0.0/0 "

	if [ "${NO_REVERSE_PROXIES}" = "0" ]
	then
		#  if ( [ "${all_dns_proxy_ips}" = "" ] )
		#  then
		#          rule_ssl=" protocol:tcp,ports:443,address:0.0.0.0/0 "
		#  elif ( [ "${all_dns_proxy_ips}" != "" ] )
		if [ "$(${GREP} "^WEBSERVERPORTS:" ${BUILD_HOME}/configuration/firewall.dat | ${GREP} cloudflare)" != "" ] && [ "${all_dns_proxy_ips}" != "" ]
		then
			for ip in ${all_dns_proxy_ips}
			do
				rule_ssl="${rule_ssl} protocol:tcp,ports:443,address:${ip} "
			done
		fi
	fi

	rule_build_machine=""
	rule_build_machine_ssl=""

	if [ "${BUILD_MACHINE_VPC}" = "0" ]
	then
		rule_build_machine=" protocol:tcp,ports:${SSH_PORT},address:${build_machine_ip}/32 "
		if [ "${NO_REVERSE_PROXIES}" = "0" ]
		then
			rule_build_machine_ssl=" protocol:tcp,ports:443,address:${build_machine_ip}/32 "
		fi
	fi

	rules="${firewall_rules}${rule_vpc_ssh}${rule_icmp}${rule_ssl}${rule_vpc_ssl}${rule_build_machine}${rule_build_machine_ssl}"

fi

if [ "${firewall_name}" = "adt-database" ]
then
	machine_identifier="db-${REGION}-${BUILD_IDENTIFIER}"
	firewall_rules=" $(digitalocean_firewall_rules "${database_firewall_ports}" )"
	rule_vpc_ssh=" protocol:tcp,ports:${SSH_PORT},address:${VPC_IP_RANGE} "
	rule_vpc_db=" protocol:tcp,ports:${DB_PORT},address:${VPC_IP_RANGE} "

	rule_icmp=" protocol:icmp,address:0.0.0.0/0 "

	rule_build_machine=""
	if [ "${BUILD_MACHINE_VPC}" = "0" ]
	then
		rule_build_machine=" protocol:tcp,ports:${SSH_PORT},address:${build_machine_ip}/32 "
	fi

	rules="${firewall_rules}${rule_vpc_ssh}${rule_vpc_db}${rule_icmp}${rule_build_machine}"
fi

rules="$(${ECHO} ${rules} | ${TR} -s ' ')"

rules="${rules} ${firewall_rules}"
rules=$("${ECHO}" ${rules} | "${SED}" 's; ;\n;g' | "${SORT}" -u)
rules="$(${ECHO} ${rules} | ${SED} -e 's;\n; ;g' -e 's; $;;g')"

/usr/local/bin/doctl compute firewall add-rules ${firewall_id} --inbound-rules "${rules}" --outbound-rules "protocol:tcp,ports:all,protocol:tcp,ports:all,address:0.0.0.0/0 protocol:udp,ports:all,address:0.0.0.0/0 protocol:icmp,address:0.0.0.0/0"

machine_ids=""
while [ "${machine_ids}" = "" ]
do
	machine_ids="$("${list_server_i_ds_script}" "${machine_identifier}")"
	"${SLEEP}" 5
done

for machine_id in ${machine_ids}
do
	/usr/local/bin/doctl compute firewall add-droplets ${firewall_id} --droplet-ids ${machine_id}
done
