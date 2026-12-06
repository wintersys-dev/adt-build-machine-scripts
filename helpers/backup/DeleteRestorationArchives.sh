#!/bin/sh
#: Name:        DeleteRestorationArchives.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (DeleteRestorationArchives.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DeleteRestorationArchives.sh [options]
#:              DeleteRestorationArchives.sh [-h|--help]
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

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
list_from_datastore_script="${BUILD_HOME}/services/datastore/operations/ListFromDatastore.sh"
delete_from_datastore_script="${BUILD_HOME}/services/datastore/operations/DeleteFromDatastore.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"
website_identifier="$(${ECHO} ${WEBSITE_URL} | ${AWK} -F'.' '{print $2}')"

periodicities="hourly, daily, weekly, monthly, bimonthly"
"${ECHO}" "Please enter the periodicity of the backup you want to restore, one of ${periodicities}"

read periodicity

while [ "$(${ECHO} ${periodicities} | ${GREP} ${periodicity})" = "" ]
do
	"${ECHO}" "That's not a valid perodicity please enter a periodicity of ${periodicities}"
	read periodicity
done

archives="$("${list_from_datastore_script}" "backup-webroot" "root" ${periodicity} | ${GREP} "ARCHIVE" | ${SED} 's/.*ARCHIVE/ARCHIVE/g')"
archives="$(${ECHO} ${archives} | ${TR} '\n' ' ')"
"${ECHO}" "${archives}"

"${ECHO}" "Above are the available archives that you can restore from"
"${ECHO}" "Please copy and paste the list of archives that you want to delete as they appear above, for example 'ARCHIVE.2026-07-07-16hr ARCHIVE.2026-07-07-10hr''"

read archives

"${ECHO}" "Please enter one of 'local' or 'distributed'"
read mode

while [ "$(${ECHO} 'local distributed' | "${GREP}" ${mode})" = "" ]
do
	"${ECHO}" "That's not a valid archive please enter an mode of local or distributed"
	read mode
done

"${ECHO}" "Are you sure you want to delete these archives (y|Y) : ${archives}"
read response

if [ "${response}" != "y" ] && [ "${response}" != "Y" ]
then
	"${ECHO}" "OK...exiting"
	exit
fi

for archive in ${archives}
do
	"${delete_from_datastore_script}" "backup-webroot" "applicationsourcecode.tar.gz.${archive}" "${mode}" "${periodicity}" "local"
	"${delete_from_datastore_script}" "backup-db" "${website_identifier}-DB-backup.tar.gz.${archive}" "${mode}" "${periodicity}" "local"
done
