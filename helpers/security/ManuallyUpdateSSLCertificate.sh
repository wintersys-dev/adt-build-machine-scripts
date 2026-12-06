#!/bin/sh
#: Name:        ManuallyUpdateSSLCertificate.sh
#: Purpose:     If you have bought your own ssl certificate from a 3rd party, then you can use
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ManuallyUpdateSSLCertificate.sh [options]
#:              ManuallyUpdateSSLCertificate.sh [-h|--help]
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

copy_to_autoscaler_script="./CopyToAutoscaler.sh"
copy_to_webserver_script="./CopyToWebserver.sh"

if [ ! -f  ./ManuallyUpdateSSLCertificate.sh ]
then
	"${ECHO}" "Sorry, this script has to be run from the ${BUILD_HOME}/helpers/security subdirectory"
	exit
fi

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

BUILD_IDENTIFIER="$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER)"

"${ECHO}" "Which Cloudhost are you using for this server?"
"${ECHO}" "(1) Digital Ocean (2) Exoscale (3) Linode (4) Vultr"
read response

if [ "${response}" = "1" ]
then
	CLOUDHOST="digitalocean"
elif [ "${response}" = "2" ]
then
	CLOUDHOST="exoscale"
elif [ "${response}" = "3" ]
then
	CLOUDHOST="linode"
elif [ "${response}" = "4" ]
then
	CLOUDHOST="vultr"
fi

if [ "${CLOUDHOST}" != "$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST)" ]
then
	"${ECHO}" "Your chosen cloudhost provider is different to your active cloudhost provider on this build machine"
	"${ECHO}" "Do you want to set your chosen cloudhost to be the active cloudhost provider (Y|y)"
	read response
	if [ "${response}" = "Y" ] || [ "${response}" = "y" ]
	then
		"${ECHO}" "${CLOUDHOST}" > ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST
	fi
fi

"${ECHO}"
"${ECHO}" "I can currently find the following domains"
domains="$(${LS} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ssl)"
"${ECHO}"
"${ECHO}" ${domains}
"${ECHO}"
"${ECHO}" "Please enter the URL for the domain you are updating"
read WEBSITE_URL

while [ "$(${ECHO} ${domains} | ${GREP} ${WEBSITE_URL})" = "" ]
do
	"${ECHO}" "Sorry, that is not a matched domain name, please try again..."
	read WEBSITE_URL
done

if [ -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ssl/${WEBSITE_URL}/fullchain.pem ]
then
	"${ECHO}" "Found a certificate for this domain. For your info, this is its expiry date"
	"${OPENSSL}" x509 -in ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ssl/${WEBSITE_URL}/fullchain.pem -noout -enddate
fi

"${ECHO}" "Please paste your new SSL certificate chain. <ctrl-d> when done and please make sure the chain is exactly as intended"
"${ECHO}" "ESSENTIAL - Only copy from the first dash in the file '-' to the last dash in the file. Do not copy any prefixed whitespace or suffixed whitespace"

chain=$(cat)

"${CP}" ${BUILD_HOME}/ssl/${WEBSITE_URL}/fullchain.pem ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ssl/${WEBSITE_URL}/fullchain.pem.previous.$("${DATE}" | "${SED}" 's/ //g')
"${ECHO}" "${chain}" > ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ssl/${WEBSITE_URL}/fullchain.pem
"${ECHO}"
"${ECHO}" "Please paste your new SSL private key. <ctrl-d> when done and please make sure the chain is exactly as intended"
"${ECHO}" "ESSENTIAL - Only copy from the first dash in the file '-' to the last dash in the file. Do not copy any prefixed whitespace or suffixed whitespace"

privkey=$(cat)

"${CP}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ssl/${WEBSITE_URL}/privkey.pem ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ssl/${WEBSITE_URL}/privkey.pem.previous.$("${DATE}" | "${SED}" 's/ //g')
"${ECHO}" "${privkey}" > ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ssl/${WEBSITE_URL}/privkey.pem
cd ${BUILD_HOME}/helpers/servers

sourcefile="SSL"
"${ECHO}"
"${ECHO}" "OK, about to update the copy of your SSL certificate on the autoscaler. Are you sure? <enter> for yes, <ctrl-c> for no"
read x
. "${copy_to_autoscaler_script}"

"${ECHO}"
"${ECHO}" "OK, about to update the copy of your SSL certificate on the webserver(s). Are you sure? <enter> for yes, <ctrl-c> for no"
read x
. "${copy_to_webserver_script}"
