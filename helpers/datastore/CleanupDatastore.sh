#!/bin/sh
#: Name:        CleanupDatastore.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (CleanupDatastore.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       CleanupDatastore.sh [options]
#:              CleanupDatastore.sh [-h|--help]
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

list_datastore_script="${BUILD_HOME}/services/datastore/operations/ListDatastore.sh"
delete_datastore_script="${BUILD_HOME}/services/datastore/operations/DeleteDatastore.sh"

if [ ! -f  ./CleanupDatastore.sh ]
then
	"${ECHO}" "Sorry, this script has to be run from the ${BUILD_HOME}/helpers/datastore subdirectory"
	exit
fi

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

"${ECHO}" "Which datastore service are you using? 1) Digital Ocean 2) Exoscale 3) Linode 4) Vultr. Please Enter the number for your cloudhost"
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

buckets=$("${list_datastore_script}" "all" | "${AWK}" '{print $NF}' | "${SED}" 's,s3://,,' | "${GREP}" '^adt-')

for bucket in ${buckets}
do
	"${ECHO}" "Have found bucket: ${bucket} do you want to delete it, (Y|N)"
	read response

	if [ "${response}" = "y" ] || [ "${response}" = "Y" ]
	then
		"${delete_datastore_script}" "ad-hoc" "distributed" "${bucket}"
	fi
done
