#!/bin/sh
#: Name:        linode.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (linode.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       linode.sh [options]
#:              linode.sh [-h|--help]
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

set -x

# shellcheck disable=SC2034
dns_linode_info='Linode.com (Old)
Deprecated. Use dns_linode_v4
Site: Linode.com
'

########  Public functions #####################
#
#Usage: add  _acme-challenge.www.domain.com   "XKrxpRBosdIKFzxW_CT3KLZNf6q0HG9i01zxXp5CPBs"
dns_linode_v4_add() {
	full_domain=$1
	txtvalue=$2

	_domain="$(${ECHO} "${full_domain}" | cut -d '.' -f 3-)"
	_sub_domain="$(${ECHO} "${full_domain}" | cut -d'.' -f1,2)"

	_debug _sub_domain "$_sub_domain"
	_debug _domain "$_domain"

	_info "Adding record"

	BUILD_HOME="$(cat /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi

	TOKEN="$("${get_variable_value_script}" TOKEN)"

	_domain_id="$(curl -H "Authorization: Bearer $TOKEN" https://api.linode.com/v4/domains | jq -r '.data[] | select(.domain | contains("'$_domain'")).id')"
	curl -s -X POST -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" -d '{ "type": "TXT", "name": "'"${_sub_domain}"'", "target": "'${txtvalue}'", "ttl_sec": 60 }' https://api.linode.com/v4/domains/${_domain_id}/records

	if [ "$(curl -s -H "Authorization: Bearer $TOKEN" "https://api.linode.com/v4/domains/${_domain_id}/records" | jq -r '.data[] | select(.type == "TXT") | .target' | "${GREP}" ${txtvalue})" != "" ]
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

#fulldomain txtvalue
dns_linode_v4_rm() {
	full_domain=$1
	txtvalue=$2

	BUILD_HOME="$(cat /home/buildhome.dat)"
	TOKEN="$("${get_variable_value_script}" TOKEN)"

	_domain="$(${ECHO} "${full_domain}" | cut -d '.' -f 3-)"
	_sub_domain="$(${ECHO} "${full_domain}" | cut -d'.' -f1,2)"

	_domain_id="$(curl -H "Authorization: Bearer $TOKEN" https://api.linode.com/v4/domains | jq -r '.data[] | select(.domain | contains("'$_domain'")).id')"
	_record_id="$(curl -s "https://api.linode.com/v4/domains/${_domain_id}/records" -H "Authorization: Bearer $TOKEN" | jq -r '.data[] | select (.name == "'${_sub_domain}'") | .id')"

	curl -s -X DELETE -H "Authorization: Bearer $TOKEN"  "https://api.linode.com/v4/domains/${_domain_id}/records/${_record_id}"

	if [ "$(curl -H "Authorization: Bearer $TOKEN" https://api.linode.com/v4/domains | jq -r '.data[] | select(.domain | contains("'$_domain'")).id')" != "" ]
	then
		_info "Removed, OK"
		return 0
	fi

	_err "Remove txt record error."
	return 1

}
