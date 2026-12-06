#!/bin/sh
#: Name:        AllowLaptopIP.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (AllowLaptopIP.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       AllowLaptopIP.sh [options]
#:              AllowLaptopIP.sh [-h|--help]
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

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

get_from_datastore_script="${BUILD_HOME}/services/datastore/operations/GetFromDatastore.sh"
mount_datastore_script="${BUILD_HOME}/services/datastore/operations/MountDatastore.sh"
put_to_datastore_script="${BUILD_HOME}/services/datastore/operations/PutToDatastore.sh"

if [ "$(${LS} /root/FIREWALL-BUCKET:*  2>/dev/null)" != "" ]
then
	IDENTIFIER="$(${LS} /root/FIREWALL-BUCKET:* | ${AWK} -F':' '{print $NF}'  2>/dev/null)"
else
	"${ECHO}" "You can't run this script until you have performed at least one deployment of your web property"
	"${ECHO}" "When you make your first deployment this will tell me the access and secret keys that I need to access your datastore"
	"${ECHO}" "Without access to your datastore, this mecahnism won't work"
	exit
fi

if [ ! -f  ./AllowLaptopIP.sh ]
then
	"${ECHO}" "Sorry, this script has to be run from the helpers subdirectory"
	exit
fi

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

"${ECHO}" "Please enter the name of the build of the server you wish to connect with"
read BUILD_IDENTIFIER
"${ECHO}" "${BUILD_IDENTIFIER}" > ${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER

"${ECHO}" "Which datastore provider are you using? 1) Digital Ocean 2) Exoscale 3) Linode 4) Vultr. Please Enter the number for your cloudhost"
read response
if [ "${response}" = "1" ]
then
	DATASTORE_PROVIDER="digitalocean"
elif [ "${response}" = "2" ]
then
	DATASTORE_PROVIDER="exoscale"
elif [ "${response}" = "3" ]
then
	DATASTORE_PROVIDER="linode"
elif [ "${response}" = "4" ]
then
	DATASTORE_PROVIDER="vultr"
else
	"${ECHO}" "Unrecognised  cloudhost. Exiting ...."
	exit
fi

if [ "${DATASTORE_PROVIDER}" != "$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST)" ]
then
	"${ECHO}" "Your chosen cloudhost provider is different to your active cloudhost provider on this build machine"
	"${ECHO}" "Do you want to set your chosen cloudhost to be the active cloudhost provider (Y|y)"
	read response
	if [ "${response}" = "Y" ] || [ "${response}" = "y" ]
	then
		"${ECHO}" "${DATASTORE_PROVIDER}" > ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST
	fi
fi

if [ ! -d ${BUILD_HOME}/runtime/${DATASTORE_PROVIDER}/${BUILD_IDENTIFIER}/ips ]
then
	"${MKDIR}" -p ${BUILD_HOME}/runtime/${DATASTORE_PROVIDER}/${BUILD_IDENTIFIER}/ips
fi

"${ECHO}" "Please enter the IP address of your laptop that you are modifying access for. You can find the ip address of your laptop using: www.whatsmyip.com"
read ip

"${ECHO}" "Do you want to add or remove access for this ip address?"
"${ECHO}" "1) Add  2) Remove"
read mode

while [ "$(${ECHO} "1 2" | ${GREP} ${mode})" = "" ]
do
	"${ECHO}" "I don't recognise that input..."
	"${ECHO}" "Please enter 1 or 2"
	read mode
done

"${get_from_datastore_script}" "auth" "authorised-ips.dat" "${BUILD_HOME}/runtime/${DATASTORE_PROVIDER}/${BUILD_IDENTIFIER}/ips" "${IDENTIFIER}"

if [ ! -f ${BUILD_HOME}/runtime/${DATASTORE_PROVIDER}/${BUILD_IDENTIFIER}/ips/authorised-ips.dat ]
then
	"${ECHO}" "Couldn't find existing authorised ip addresses"
	"${mount_datastore_script}" "auth" "local" "${IDENTIFIER}"
fi

if [ "${mode}" = "1" ]
then
	"${ECHO}" ${ip} >> ${BUILD_HOME}/runtime/${DATASTORE_PROVIDER}/${BUILD_IDENTIFIER}/ips/authorised-ips.dat
else
	"${SED}" -i "/${ip}/d" ${BUILD_HOME}/runtime/${DATASTORE_PROVIDER}/${BUILD_IDENTIFIER}/ips/authorised-ips.dat
fi

"${CAT}" ${BUILD_HOME}/runtime/${DATASTORE_PROVIDER}/${BUILD_IDENTIFIER}/ips/authorised-ips.dat | "${SORT}" | "${UNIQ}" >> ${BUILD_HOME}/runtime/${DATASTORE_PROVIDER}/${BUILD_IDENTIFIER}/ips/authorised-ips.dat.$$
"${MV}" ${BUILD_HOME}/runtime/${DATASTORE_PROVIDER}/${BUILD_IDENTIFIER}/ips/authorised-ips.dat.$$ ${BUILD_HOME}/runtime/${DATASTORE_PROVIDER}/${BUILD_IDENTIFIER}/ips/authorised-ips.dat
"${put_to_datastore_script}" "auth" "${BUILD_HOME}/runtime/${DATASTORE_PROVIDER}/${BUILD_IDENTIFIER}/ips/authorised-ips.dat" "root" "local" "no" "${IDENTIFIER}"
"${TOUCH}"  ${BUILD_HOME}/runtime/${DATASTORE_PROVIDER}/${BUILD_IDENTIFIER}/FIREWALL-EVENT
"${put_to_datastore_script}" "auth" "${BUILD_HOME}/runtime/${DATASTORE_PROVIDER}/${BUILD_IDENTIFIER}/FIREWALL-EVENT" "root" "local" "no" "${IDENTIFIER}"
"${RM}" ${BUILD_HOME}/runtime/${DATASTORE_PROVIDER}/${BUILD_IDENTIFIER}/FIREWALL-EVENT
