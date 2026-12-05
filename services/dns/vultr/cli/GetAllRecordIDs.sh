#!/bin/sh
#: Name:        GetAllRecordIDs.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (GetAllRecordIDs.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       GetAllRecordIDs.sh [options]
#:              GetAllRecordIDs.sh [-h|--help]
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
websiteurl="${2}"
email="${3}"
credentials="${4}"
dns="${5}"

if [ "${dns}" = "cloudflare" ]
then
	if [ "$(${ECHO} ${credentials} | ${GREP} ':::')" != "" ]
	then
		api_token="$(${ECHO} ${credentials} | ${AWK} -F':::' '{print $2}')"
		"${CURL}" -X GET "https://api.cloudflare.com/client/v4/zones/${zoneid}/dns_records?type=A&name=${websiteurl}&page=1&per_page=20&order=type&direction=desc&match=all" --header "Authorization: Bearer ${api_token}" --header "Content-Type: application/json"  | "${JQ}" -r '.result[].id'
	else
		authkey="${credentials}"
		"${CURL}" -X GET "https://api.cloudflare.com/client/v4/zones/${zoneid}/dns_records?type=A&name=${websiteurl}&page=1&per_page=20&order=type&direction=desc&match=all" -H "X-Auth-Email: ${email}" -H "X-Auth-Key: ${authkey}" -H "Content-Type: application/json" | "${JQ}" -r '.result[].id'
	fi
fi

websiteurl="${2}"
domainurl="$(${ECHO} ${2} | ${CUT} -d'.' -f2-)"
subdomain="$(${ECHO} ${2} | ${AWK} -F'.' '{print $1}')"
dns="${5}"

if [ "${dns}" = "digitalocean" ]
then
	/usr/local/bin/doctl compute domain records list ${domainurl} --config /root/.config/doctl/dns-do-config.yaml -o json | "${JQ}" -r '.[] | select (.type == "A") | select (.name == "'${subdomain}'").id'
fi

domainurl="$(${ECHO} ${2} | ${CUT} -d'.' -f2-)"
subdomain="$(${ECHO} ${2} | ${AWK} -F'.' '{print $1}')"
authkey="$(${ECHO} ${4} | ${AWK} -F':' '{print $NF}')"
dns="${5}"

if [ "${dns}" = "exoscale" ]
then
	"${EXO}"  --config /root/.config/exoscale/dns-exoscale.toml -O json dns show ${domainurl}  | "${JQ}" -r '.[] | select (.name | contains("'${subdomain}'")).id'
	#Alternative
	#/usr/bin/curl  -H "X-DNS-Token: ${authkey}" -H 'Accept: application/json' https://api.exoscale.com/dns/v1/domains/${domainurl}/records | /usr/bin/jq --arg tmp_subdomain "${subdomain}" '.[].record | select (.name == $tmp_subdomain) | .id'
fi

domain_url="$(${ECHO} ${2} | ${CUT} -d'.' -f2-)"
subdomain="$(${ECHO} ${2} | ${AWK} -F'.' '{print $1}')"
dns="${5}"

if [ "${dns}" = "linode" ]
then
	linode_config_file="/root/.config/dns-linode-cli"

	if [ -f /root/snap/linode-cli/current/.config/linode-cli ]
	then
		linode_config_file="/root/snap/linode-cli/current/.config/linode-cli"
	fi

	export LINODE_CLI_CONFIG=${linode_config_file}

	domain_id="$(/usr/local/bin/linode-cli domains list --no-defaults --json | ${JQ} -r '.[] | select (.domain | contains("'${domain_url}'")).id')"
	# /usr/local/bin/linode-cli domains records-list ${domain_id}  --name "${subdomain}" --no-defaults --json | /usr/bin/jq -r '.[] | select (.name == "'${subdomain}'").id'
	/usr/local/bin/linode-cli domains records-list ${domain_id}  --name "${subdomain}" --no-defaults --json | "${JQ}" -r '.[].id'
	unset LINODE_CLI_CONFIG
fi

domainurl="$(${ECHO} ${2} | ${CUT} -d'.' -f2-)"
subdomain="$(${ECHO} ${2} | ${AWK} -F'.' '{print $1}')"
authkey="${4}"
dns="${5}"

if [ "${dns}" = "vultr" ]
then
	"${VULTR}" dns record list ${domainurl} --config /root/.dns-vultr-cli.yaml -o json | "${JQ}" -r '.records[] | select (.name == "'${subdomain}'").id'
fi
