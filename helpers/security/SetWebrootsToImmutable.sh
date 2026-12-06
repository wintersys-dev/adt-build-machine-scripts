#!/bin/sh
#: Name:        SetWebrootsToImmutable.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (SetWebrootsToImmutable.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       SetWebrootsToImmutable.sh [options]
#:              SetWebrootsToImmutable.sh [-h|--help]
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

list_from_datastore_script="${BUILD_HOME}/services/datastore/operations/ListFromDatastore.sh"
delete_from_datastore_script="${BUILD_HOME}/services/datastore/operations/DeleteFromDatastore.sh"
put_to_datastore_script="${BUILD_HOME}/services/datastore/operations/PutToDatastore.sh"

if [ ! -f  ./SetWebrootsToImmutable.sh ]
then
	"${ECHO}" "Sorry, this script has to be run from the ${BUILD_HOME}/helpers/securitysubdirectory"
	exit
fi

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

"${ECHO}" "Which cloudhost service are you using? 1) Digital Ocean 2) Exoscale 3) Linode 4) Vultr. Please Enter the number for your cloudhost"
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
else
	"${ECHO}" "Unrecognised  cloudhost. Exiting ...."
	exit
fi

"${ECHO}" "Please enter the name of the build of the server you wish to connect with"
"${LS}" ${BUILD_HOME}/runtime/${CLOUDHOST}
read BUILD_IDENTIFIER

"${ECHO}" "Do you want to make your webroot(s) 1) Mutable or 2)Immutable"
read response

while [ "$(${ECHO} 1 2 | ${GREP} ${response})" = "" ]
do
	"${ECHO}" "That's not a valid response please enter 1 or 2"
	read response
done

if [ "${response}" = "1" ]
then
	marker_file="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/MUTABLE-WEBROOT"
else
	marker_file="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/IMMUTABLE-WEBROOT"
fi

"${TOUCH}" ${marker_file}

if [ "${response}" = "1" ]
then
	if [ "$("${list_from_datastore_script}" "config" "IMMUTABLE-WEBROOT")" != "" ]
	then
		"${delete_from_datastore_script}" "config" "IMMUTABLE-WEBROOT" "local"
	fi
elif [ "${response}" = "2" ]
then
	if [ "$("${list_from_datastore_script}" "config" "MUTABLE-WEBROOT")" != "" ]
	then
		"${delete_from_datastore_script}" "config" "MUTABLE-WEBROOT" "local"
	fi
fi

"${put_to_datastore_script}" "config" "${marker_file}" "root" "distributed" "no"

"${ECHO}" "Marker file ${marker_file} written to datastore"

if [ -f ${marker_file} ]
then
	"${RM}" ${marker_file}
fi
