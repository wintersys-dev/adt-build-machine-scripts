#!/bin/sh
#: Name:        digitalocean.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (digitalocean.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       digitalocean.sh [options]
#:              digitalocean.sh [-h|--help]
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

acme_script="github.com/acmesh-official/acme.sh"

dns_dgon_info='DigitalOcean.com
Site: DigitalOcean.com/help/api/
Docs: "${acme_script}"/wiki/dnsapi#dns_dgon
Options:
DO_API_KEY API Key
Author: <github@thewer.com>
'

#set -x

#####################  Public functions  #####################

## Create the text record for validation.
## Usage: fulldomain txtvalue
## EG: "_acme-challenge.www.other.domain.com" "XKrxpRBosdq0HG9i01zxXp5CPBs"
dns_dgon_add() {
	fulldomain="$("${ECHO}" "$1" | _lower_case)"
	txtvalue=$2

	_sub_domain="$(${ECHO} ${fulldomain} | ${CUT} -d '.' -f -2)"
	_domain="$(${ECHO} ${fulldomain} | ${CUT} -d '.' -f 3-)"

	_debug _sub_domain "$_sub_domain"
	_debug _domain "$_domain"

	_info "Adding record"

	if [ "$(/usr/local/bin/doctl compute domain records list $_domain --config /root/.config/doctl/dns-do-config.yaml -o json | ${JQ} -r '.[] | select ( .data | contains ( "'$txtvalue'")).id')" = "" ]
	then
		/usr/local/bin/doctl compute domain records create --record-type TXT --record-name $_sub_domain --record-data $txtvalue  --record-ttl 60 --config /root/.config/doctl/dns-do-config.yaml $_domain
	fi

	if [ "$(/usr/local/bin/doctl compute domain records list $_domain --config /root/.config/doctl/dns-do-config.yaml -o json | ${JQ} -r '.[] | select ( .data | contains ( "'$txtvalue'")).id')" != "" ]
	then
		_info "Added, OK"
		return 0
	fi

	if [ "${txtvalue}" = "" ]
	then
		_err "No txt record provided, have you reached your certificate issuance limit?"
	else
		_err "Add txt record error"
	fi
	return 1

}

## Remove the txt record after validation.
## Usage: fulldomain txtvalue
## EG: "_acme-challenge.www.other.domain.com" "XKrxpRBosdq0HG9i01zxXp5CPBs"
dns_dgon_rm() {
	fulldomain="$("${ECHO}" "$1" | _lower_case)"
	txtvalue=$2

	_domain="$(${ECHO} ${fulldomain} | ${CUT} -d '.' -f 3-)"
	_domain_id="$(/usr/local/bin/doctl compute domain records list $_domain --config /root/.config/doctl/dns-do-config.yaml -o json | ${JQ} -r '.[] | select ( .data | contains ( "'$txtvalue'")).id')"

	if [ "$(/usr/local/bin/doctl compute domain records list $_domain --config /root/.config/doctl/dns-do-config.yaml -o json | ${JQ} -r '.[] | select ( .data | contains ( "'$txtvalue'")).id')" != "" ]
	then
		/usr/local/bin/doctl compute domain records delete $_domain ${_domain_id}  --force --config /root/.config/doctl/dns-do-config.yaml
	fi

	if [ "$(/usr/local/bin/doctl compute domain records list $_domain --config /root/.config/doctl/dns-do-config.yaml -o json | ${JQ} -r '.[] | select ( .data | contains ( "'$txtvalue'")).id')" = "" ]
	then
		_info "Removed, OK"
		return 0
	fi

	_err "Remove txt record error."
	return 1
}
