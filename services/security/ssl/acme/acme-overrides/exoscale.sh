#!/bin/sh
#: Name:        exoscale.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (exoscale.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       exoscale.sh [options]
#:              exoscale.sh [-h|--help]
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

dns_exoscale_info='Exoscale.com
Site: Exoscale.com
Docs: "${acme_script}"/wiki/dnsapi#dns_exoscale
'

########  Public functions #####################

# Usage: add  _acme-challenge.www.domain.com   "XKrxpRBosdIKFzxW_CT3KLZNf6q0HG9i01zxXp5CPBs"
# Used to add txt record
dns_exoscale_add() {
	fulldomain=$1
	txtvalue=$2

	_sub_domain="$(${ECHO} ${fulldomain} | ${CUT} -d '.' -f -2)"
	_domain="$(${ECHO} ${fulldomain} | ${CUT} -d '.' -f 3-)"

	_debug _sub_domain "$_sub_domain"
	_debug _domain "$_domain"

	_info "Adding record"

	if [ "$(${EXO} dns show $_domain --config /root/.config/exoscale/dns-exoscale.toml -O json | ${JQ} -r '.[] | select ( .content | contains ( "'$txtvalue'")).id')" = "" ]
	then
		"${EXO}" dns add TXT $_domain -c $txtvalue -n $_sub_domain -t 120 --config /root/.config/exoscale/dns-exoscale.toml
	fi

	if [ "$(${EXO} dns show $_domain --config /root/.config/exoscale/dns-exoscale.toml -O json | ${JQ} -r '.[] | select ( .content | contains ( "'$txtvalue'")).id')" != "" ]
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

# Usage: fulldomain txtvalue
# Used to remove the txt record after validation
dns_exoscale_rm() {
	fulldomain=$1
	txtvalue=$2

	_domain="$(${ECHO} ${fulldomain} | ${CUT} -d '.' -f 3-)"
	_domain_id="$(${EXO} dns show $_domain --config /root/.config/exoscale/dns-exoscale.toml -O json | ${JQ} -r '.[] | select ( .content | contains ( "'$txtvalue'")).id')"

	if [ "$(${EXO} dns show $_domain --config /root/.config/exoscale/dns-exoscale.toml -O json | ${JQ} -r '.[] | select ( .content | contains ( "'$txtvalue'")).id')" != "" ]
	then
		"${EXO}" dns remove $_domain $_domain_id --force --config /root/.config/exoscale/dns-exoscale.toml
	fi

	if [ "$(${EXO} dns show $_domain --config /root/.config/exoscale/dns-exoscale.toml -O json | ${JQ} -r '.[] | select ( .content | contains ( "'$txtvalue'")).id')" = "" ]
	then
		_info "Removed, OK"
		return 0
	fi

	_err "Remove txt record error."
	return 1
}
