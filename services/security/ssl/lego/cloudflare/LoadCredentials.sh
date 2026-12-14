#!/bin/sh
#: Name:        LoadCredentials.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (LoadCredentials.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       LoadCredentials.sh [options]
#:              LoadCredentials.sh [-h|--help]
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

get_zone_id_script="${BUILD_HOME}/services/dns/GetZoneID.sh"
create_zone_script="${BUILD_HOME}/services/dns/CreateZone.sh"

zone_name="$("${PRINTF}" '%s\n' "${WEBSITE_URL}" | "${CUT}" -d'.' -f2-)"
set +e
zone_id="$("${get_zone_id_script}" "${zone_name}")"
set -e

if [ -z "${zone_id}" ]
then
	"${create_zone_script}" "${WEBSITE_URL}"
fi

case "${DNS_SECURITY_KEY}" in
	*:::*)
		cloudflare_dns_api_token="$("${PRINTF}" '%s\n' "${DNS_SECURITY_KEY}" | "${AWK}" -F':::' '{print $2}')"
		export CLOUDFLARE_DNS_API_TOKEN="${cloudflare_dns_api_token}"
		;;
	*)
		export CF_API_EMAIL="${DNS_USERNAME}"
		export CF_API_KEY="${DNS_SECURITY_KEY}"
		;;
esac
