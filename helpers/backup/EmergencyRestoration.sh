#!/bin/sh
#: Name:        EmergencyRestoration.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (EmergencyRestoration.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       EmergencyRestoration.sh [options]
#:              EmergencyRestoration.sh [-h|--help]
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

list_from_datastore_script="${BUILD_HOME}/services/datastore/operations/ListFromDatastore.sh"
delete_from_datastore_script="${BUILD_HOME}/services/datastore/operations/DeleteFromDatastore.sh"
put_to_datastore_script="${BUILD_HOME}/services/datastore/operations/PutToDatastore.sh"

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

periodicities="hourly, daily, weekly, monthly, bimonthly"
"${ECHO}" "Please enter the periodicity of the backup you want to restore, one of ${periodicities}"

read periodicity

while [ "$(${ECHO} ${periodicities} | ${GREP} ${periodicity})" = "" ]
do
	"${ECHO}" "That's not a valid perodicity please enter a periodicity of ${periodicities}"
	read periodicity
done

archives="$("${list_from_datastore_script}" "backup-webroot" "root" ${periodicity} | ${GREP} "ARCHIVE" | ${SED} 's/.*ARCHIVE/ARCHIVE/g')"

"${ECHO}" "${archives}"

"${ECHO}" "Above are the available archives that you can restore from"
"${ECHO}" "Please type exactly the name of the archive you want to restore as it appears above, for example 'ARCHIVE.2026-07-07-16hr'"

read archive

while [ "$(${ECHO} ${archives} | ${GREP} ${archive})" = "" ]
do
	"${ECHO}" "That's not a valid archive please enter an archive of ${archives}"
	read archive
done

"${TOUCH}" /tmp/ACTIVATE_RESTORATION.${archive}

"${ECHO}" "Do you want this to be a distributed or local restoration?"
"${ECHO}" "Please enter one of 'local' or 'distributed'"
read mode

while [ "$(${ECHO} 'local distributed' | "${GREP}" ${mode})" = "" ]
do
	"${ECHO}" "That's not a valid archive please enter an mode of local or distributed"
	read mode
done

marker="$("${list_from_datastore_script}" "config" "ACTIVATE_RESTORATION" | ${GREP} -o "ACTIVATE_RESTORATION.*")"

if [ "${marker}" != "" ]
then
	"${delete_from_datastore_script}" "config" "${marker}" "local"
fi

"${put_to_datastore_script}" "config" "/tmp/ACTIVATE_RESTORATION.${archive}" "" "${mode}" "no"
