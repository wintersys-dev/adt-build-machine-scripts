#!/bin/sh
#: Name:        AddRecord.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (AddRecord.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       AddRecord.sh [options]
#:              AddRecord.sh [-h|--help]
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

zoneid="${1}"
email="${2}"
credentials="${3}"
websiteurl="${4}"
ip="${5}"
proxied="${6}"
dns="${7}"

if [ "${dns}" = "cloudflare" ]
then
	if [ "$(${ECHO} ${credentials} | ${GREP} ':::')" != "" ]
	then
		api_token="$(${ECHO} ${credentials} | ${AWK} -F':::' '{print $2}')"
		"${CURL}" -X POST "https://api.cloudflare.com/client/v4/zones/${zoneid}/dns_records" --header "Authorization: Bearer ${api_token}" --header "Content-Type: application/json" --data '{"type":"A","name":"'${websiteurl}'","content":"'${ip}'","proxiable":true,"proxied":'${proxied}',"ttl":120}'
	else
		authkey="${credentials}"
		"${CURL}" -X POST "https://api.cloudflare.com/client/v4/zones/${zoneid}/dns_records" -H "X-Auth-Email: ${email}" -H "X-Auth-Key: ${authkey}" -H "Content-Type: application/json" --data '{"type":"A","name":"'${websiteurl}'","content":"'${ip}'","proxiable":true,"proxied":'${proxied}',"ttl":120}'
	fi
fi

websiteurl="${4}"
domainurl="$(${ECHO} ${4} | ${CUT} -d'.' -f2-)"
subdomain="$(${ECHO} ${4} | ${AWK} -F'.' '{print $1}')"
ip="${5}"
dns="${7}"

if [ "${dns}" = "digitalocean" ]
then
	#Make damn sure that the DNS record gets added to the DNS system
	count="0"
	while [ "${count}" -lt "5" ] && [ "$(/usr/local/bin/doctl compute domain records list ${domainurl} --config /root/.config/doctl/dns-do-config.yaml -o json | ${JQ} -r '.[] | select (.data == "'${ip}'").id')" = "" ]
	do
		count="$((count + 1))"
		/usr/local/bin/doctl compute domain records create --record-type A --record-name ${subdomain} --record-data ${ip}  --record-ttl 60 ${domainurl} --config /root/.config/doctl/dns-do-config.yaml
		if [ "$?" != "0" ]
		then
			"${SLEEP}" 10
		fi
	done

	if [ "${count}" = "5" ]
	then
		"${TOUCH}" /tmp/END_IT_ALL
	fi
fi

subdomain="$(${ECHO} ${4} | ${AWK} -F'.' '{print $1}')"
domainurl="$(${ECHO} ${4} | ${CUT} -d'.' -f2-)"
ip="${5}"
dns="${7}"

if [ "${dns}" = "exoscale" ]
then
	#Make damn sure that the DNS record gets added to the DNS system

	count="0"
	domain__id=""
	while [ "${count}" -lt "5" ] && [ "${domain_id}" = "" ]
	do
		domain_id="$(${EXO} dns list --config /root/.config/exoscale/dns-exoscale.toml -O json -O json | ${JQ} -r '.[] | select (.name == "'${domainurl}'").id')"
		"${SLEEP}" 10
		count="$((count + 1))"
	done

	if [ "${domain_id}" != "" ]
	then
		count="0"
		while [ "${count}" -lt "5" ] && [ "$(${EXO} dns show ${id}  --config /root/.config/exoscale/dns-exoscale.toml -O json | ${JQ} -r '.[] | select (.content == "'${ip}'").id')" = "" ]
		do
			count="$((count + 1))"
			"${EXO}" dns add A ${domainurl} -a ${ip} -n ${subdomain} -t 60  --config /root/.config/exoscale/dns-exoscale.toml
			if [ "$?" != "0" ]
			then
				"${SLEEP}" 10
			fi
		done
	fi

	if [ "${count}" = "5" ] || [ "${id}" = "" ]
	then
		"${TOUCH}" /tmp/END_IT_ALL
	fi
fi

subdomain="$(${ECHO} ${4} | ${AWK} -F'.' '{print $1}')"
domain_url="$(${ECHO} ${4} | ${CUT} -d'.' -f2-)"
ip="${5}"
dns="${7}"

if [ "${dns}" = "linode" ]
then
	linode_config_file="/root/.config/dns-linode-cli"

	if [ -f /root/snap/linode-cli/current/.config/linode-cli ]
	then
		linode_config_file="/root/snap/linode-cli/current/.config/linode-cli"
	fi

	#Make damn sure that the DNS record gets added to the DNS system
	export LINODE_CLI_CONFIG=${linode_config_file}

	count="0"
	domain__id=""
	while [ "${count}" -lt "5" ] && [ "${domain_id}" = "" ]
	do
		domain_id="$(/usr/local/bin/linode-cli domains list --no-defaults --json | ${JQ} -r '.[] | select (.domain | contains("'${domain_url}'")).id')"
		if [ "$?" != "0" ]
		then
			"${SLEEP}" 10
			count="$((count + 1))"
		fi
	done

	if [ "${domain_id}" != "" ]
	then
		count="0"
		while [ "${count}" -lt "5" ] && [ "$(/usr/local/bin/linode-cli domains records-list ${domain_id} --no-defaults --json | ${JQ} -r '.[] | select (.target == "'${ip}'").id')" = "" ]
		do
			count="$((count + 1))"
			/usr/local/bin/linode-cli domains records-create ${domain_id} --type A --name ${subdomain} --target ${ip} --ttl_sec 60 --no-defaults
			if [ "$?" != "0" ]
			then
				"${SLEEP}" 10
			fi
		done

		unset LINODE_CLI_CONFIG

		if [ "${count}" = "5" ]
		then
			"${TOUCH}" /tmp/END_IT_ALL
		fi
	fi
fi

subdomain="$(${ECHO} ${4} | ${AWK} -F'.' '{print $1}')"
domainurl="$(${ECHO} ${4} | ${CUT} -d'.' -f2-)"
ip="${5}"
dns="${7}"

if [ "${dns}" = "vultr" ]
then
	#Make damn sure that the DNS record gets added to the DNS system
	count="0"
	while [ "${count}" -lt "5" ] && [ "$(${VULTR} dns record list ${domainurl} --config /root/.dns-vultr-cli.yaml -o json | ${JQ} -r '.records[] | select (.data == "'${ip}'").id')" = "" ]
	do
		count="$((count + 1))"
		"${VULTR}" dns record create ${domainurl} -n ${subdomain} -t A -d "${ip}" --priority=10 --ttl=60 --config /root/.dns-vultr-cli.yaml
		if [ "$?" != "0" ]
		then
			"${SLEEP}" 10
		fi
	done

	if [ "${count}" = "5" ]
	then
		"${TOUCH}" /tmp/END_IT_ALL
	fi
fi
