#!/bin/sh
#: Name:        InitialiseFirewall.sh
#: Purpose:     Initialises the host firewall configuration (UFW or iptables) for the build machine.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseFirewall.sh
#:              InitialiseFirewall.sh [-h|--help]
#:              Parameters:
#:              None
#:              Environment:
#:              BUILD_HOME       Resolved automatically from /home/buildhome.dat if unset
#:              BUILD_IDENTIFIER Resolved from ${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER if unset
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - ${BUILD_HOME}/configuration/software.dat
#:              - /root/FIREWALL-INITIALISED
#:              - LogStatusMessages.sh
#:              - External binaries: cat, echo, grep, cut, awk, sed, touch, ufw, iptables, ip6tables, iptables-save, ip6tables-save
#:              Exit Codes:
#:              0          Host firewall initialised and persisted successfully (or already initialised)
#:              1          Missing configuration files, missing runtime network metadata, or unsupported firewall type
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
####################################################################################
set -e

# Resolve the toolkit root directory from the system tracking file if not already set

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"

if [ -z "${BUILD_HOME}" ]
then
	if [ -r /home/buildhome.dat ]
	then
		BUILD_HOME="$(cat /home/buildhome.dat)"
		[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

		if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
		then
			"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
			exit 0
		fi

	else
		echo "Application root configuration file missing at /home/buildhome.dat" >&2
		exit 1
	fi
fi

# Route status log entries to the centralized logging utility
status()
{
	"${log_status_messages_script}" "${1}" 2>/dev/null
}

# Guard check to prevent duplicate firewall initialisation
if [ -f /root/FIREWALL-INITIALISED ]
then
	exit 0
fi

# Extract active build identifier from runtime tracking file if unset
if [ -z "${BUILD_IDENTIFIER}" ] && [ -r "${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER" ]
then
	read -r BUILD_IDENTIFIER < "${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER"
fi

# Validate existence and readability of software configuration file
software_file="${BUILD_HOME}/configuration/software.dat"

if [ ! -f "${software_file}" ] || [ ! -r "${software_file}" ]
then
	status "Error: Cannot read software configuration file at ${software_file}"
	exit 1
fi

# Extract configured host firewall engine
firewall="$(${AWK} -F':' '/^FIREWALL:/ {print $2}' "${software_file}")"

if [ -z "${firewall}" ]
then
	status "Error: FIREWALL is not configured in ${software_file}"
	exit 1
fi

# Resolve management laptop IP and build machine SSH port from runtime metadata files
laptop_ip=""
for ip_file in "${BUILD_HOME}"/runtime/LAPTOPIP:*
do
	if [ -f "${ip_file}" ]
	then
		laptop_ip="${ip_file##*:}"
		break
	fi
done

buildmachine_ssh_port=""
for port_file in "${BUILD_HOME}"/runtime/BUILDMACHINEPORT:*
do
	if [ -f "${port_file}" ]
	then
		buildmachine_ssh_port="${port_file##*:}"
		break
	fi
done

if [ -z "${buildmachine_ssh_port}" ]
then
	status "Error: Failed to resolve build machine SSH port from ${BUILD_HOME}/runtime/BUILDMACHINEPORT:*"
	exit 1
fi

if [ "${firewall}" = "ufw" ] && [ -z "${laptop_ip}" ]
then
	status "Error: Failed to resolve management laptop IP from ${BUILD_HOME}/runtime/LAPTOPIP:*"
	exit 1
fi

# Provision host firewall rules according to the configured firewall engine
case "${firewall}" in
	ufw)
		"${ECHO}" "y" | "${UFW}" reset
		"${UFW}" default deny incoming
		"${UFW}" default allow outgoing
		"${UFW}" allow from "${laptop_ip}" to any port "${buildmachine_ssh_port}"
		"${ECHO}" "y" | "${UFW}" enable
		"${TOUCH}" /root/FIREWALL-INITIALISED
		status "Success! UFW host firewall initialised."
		;;
	iptables)
		if [ -x /usr/sbin/ufw ]
		then
			"${UFW}" disable
		fi

		# Apply IPv4 filter policies
		"${IPTABLES}" -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
		"${IPTABLES}" -A INPUT -p tcp --dport "${buildmachine_ssh_port}" -j ACCEPT
		"${IPTABLES}" -A INPUT -p icmp -m icmp --icmp-type 8 -j DROP
		"${IPTABLES}" -A INPUT -i lo -j ACCEPT
		"${IPTABLES}" -A OUTPUT -o lo -j ACCEPT
		"${IPTABLES}" -P INPUT DROP
		"${IPTABLES}" -P FORWARD DROP
		"${IPTABLES}" -P OUTPUT ACCEPT

		# Apply IPv6 perimeter defense rules
		"${IP6TABLES}" -P INPUT DROP
		"${IP6TABLES}" -P FORWARD DROP
		"${IP6TABLES}" -P OUTPUT DROP
		"${IP6TABLES}" -A INPUT -i lo -j ACCEPT
		"${IP6TABLES}" -A OUTPUT -o lo -j ACCEPT

		# Persist running iptables rules
		"${IPTABLES_SAVE}" > /etc/iptables/rules.v4
		"${IP6TABLES_SAVE}" > /etc/iptables/rules.v6
		"${TOUCH}" /root/FIREWALL-INITIALISED
		status "Success! iptables host firewall initialised."
		;;
	*)
		status "Error: Unsupported FIREWALL value (${firewall}) in ${software_file}"
		exit 1
		;;
esac

# Synchronize Fail2Ban SSH port placeholder if Fail2Ban is active
if "${GREP}" -q '^FAIL2BAN:.*active' "${software_file}"
then
	if [ -f /etc/fail2ban/jail.d/jail.local ]
	then
		"${SED}" -i "s/XXXXSSHPORTXXXX/${buildmachine_ssh_port}/g" /etc/fail2ban/jail.d/jail.local
	fi
fi

exit 0
