#!/bin/sh
#: Name:        CreateZone.sh
#: Purpose:     This script will create a zone with your DNS provider.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       CreateZone.sh [options]
#:              CreateZone.sh [-h|--help]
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
if [ -r /home/buildhome.dat ]
then
	BUILD_HOME="$(cat /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi

fi

email="${1}"
credentials="${2}"
websiteurl="$(${ECHO} ${3} | ${CUT} -d'.' -f2-)"
dns="${4}"

if [ "${dns}" = "" ]
then
	"${ECHO}" "-1"
else
	if [ "${dns}" = "cloudflare" ]
	then
		if [ "$(${ECHO} ${credentials} | ${GREP} ':::')" != "" ]
		then
			api_token="$(${ECHO} ${credentials} | ${AWK} -F':::' '{print $2}')"
			"${CURL}" -X POST "https://api.cloudflare.com/client/v4/zones" --header "Authorization: Bearer ${api_token}" --header "Content-Type: application/json" --data '{"name":"'${websiteurl}'"}' > /dev/null 2>&1
		else
			authkey="${credentials}"
			"${CURL}" -X POST "https://api.cloudflare.com/client/v4/zones" -H "X-Auth-Email: ${email}" -H "X-Auth-Key: ${authkey}" -H "Content-Type: application/json" --data '{"name":"'${websiteurl}'"' > /dev/null 2>&1
		fi
	fi

	domainurl="$(${ECHO} ${3} | ${CUT} -d'.' -f2-)"
	dns="${4}"

	if [ "${dns}" = "digitalocean" ]
	then
		if [ "$(/usr/local/bin/doctl compute domain list --config /root/.config/doctl/dns-do-config.yaml -o json | ${JQ} -r '.[] | select ( .name == "'${domainurl}'").name')" = "" ]
		then
			/usr/local/bin/doctl compute domain create ${domainurl} --config /root/.config/doctl/dns-do-config.yaml
		fi
	fi

	email="${1}"
	apikey="${2}"
	websiteurl="$(${ECHO} ${3} | ${CUT} -d'.' -f2-)"
	domainurl="$(${ECHO} ${3} | ${CUT} -d'.' -f2-)"
	dns="${4}"

	if [ "${dns}" = "exoscale" ]
	then
		if [ "$(${EXO} dns list  --config /root/.config/exoscale/dns-exoscale.toml -O json | ${JQ} -r '.[] | select (.name ="'${domainurl}'").id')" = "" ]
		then
			"${EXO}" dns create ${domainurl}  --config /root/.config/exoscale/dns-exoscale.toml
		fi
		#Alternatively:
		# /usr/bin/curl -H "X-DNS-Token: ${apikey}" -H 'Accept: application/json' -X DELETE https://api.exoscale.com/dns/v1/domains/${domainurl}/zone 1>/dev/null 2>/dev/null
		# /bin/sleep 5
		# /usr/bin/curl -H "X-DNS-Token: ${apikey}" -H 'Accept: application/json' -H 'Content-Type: application/json' -d "{\"domain\":{\"name\":\"${websiteurl}\"}}" -X POST https://api.exoscale.com/dns/v1/domains 1>/dev/null 2>/dev/null
	fi

	email="${1}"
	domainurl="$(${ECHO} ${3} | ${CUT} -d'.' -f2-)"
	dns="${4}"

	if [ "${dns}" = "linode" ]
	then
		linode_config_file="/root/.config/dns-linode-cli"

		if [ -f /root/snap/linode-cli/current/.config/linode-cli ]
		then
			linode_config_file="/root/snap/linode-cli/current/.config/linode-cli"
		fi

		export LINODE_CLI_CONFIG=${linode_config_file}

		if [ "$(/usr/local/bin/linode-cli domains list --no-defaults --json | ${JQ} -r '.[] | select ( .domain == "'${domainurl}'").domain')" = "" ]
		then
			/usr/local/bin/linode-cli domains create --type master --domain ${domainurl} --soa_email ${email} --no-defaults
		fi
		unset LINODE_CLI_CONFIG
	fi

	email="${1}"
	authkey="${2}"
	domainurl="$(${ECHO} ${3} | ${CUT} -d'.' -f2-)"
	dns="${4}"

	if [ "${dns}" = "vultr" ]
	then
		if [ "$(${VULTR} dns domain list --config /root/.dns-vultr-cli.yaml -o json | ${JQ} -r '.domains[] | select ( .domain == "'${domain_name}'").domain')" = "" ]
		then
			"${VULTR}" dns domain create -d ${domainurl} --config /root/.dns-vultr-cli.yaml
		fi
	fi
fi
