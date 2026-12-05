#!/bin/sh
#: Name:        CheckForAssetsOverwrite.sh
#: Purpose:     This script will check for assets that have been stored in a particular
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       CheckForAssetsOverwrite.sh [options]
#:              CheckForAssetsOverwrite.sh [-h|--help]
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

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
list_from_datastore_script="${BUILD_HOME}/services/datastore/operations/ListFromDatastore.sh"
is_hardcore_build_script="${BUILD_HOME}/helpers/services/IsHardcoreBuild.sh"
delete_datastore_script="${BUILD_HOME}/services/datastore/operations/DeleteDatastore.sh"

status () {
	"${log_status_messages_script}" "${1}"
}

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"
BUILD_ARCHIVE_CHOICE="$("${get_variable_value_script}" BUILD_ARCHIVE_CHOICE)"
#DIRECTORIES_TO_MOUNT="$(${BUILD_HOME}/helpers/services/GetVariableValue.sh DIRECTORIES_TO_MOUNT)"
CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
APPLICATION="$("${get_variable_value_script}" APPLICATION)"

DIRECTORIES_TO_MOUNT="$(${GREP} "^WEBROOT_ASSET_DIRECTORIES:"  ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat)"

#When we are a baseline, we want to persist all our assets to our datastore. This involves deleting any existing assets from the bucket
#we are persisting to so we issue a warning here, that the existing assets will be purged

if [ "${BUILD_ARCHIVE_CHOICE}" = "virgin" ] || [ "${BUILD_ARCHIVE_CHOICE}" = "baseline" ]
then
	status "Checking to see if there are any assets already existing for the ${WEBSITE_URL} build in your datastore..."
	for assettype in $("${ECHO}" ${DIRECTORIES_TO_MOUNT} | "${SED}" 's/:/ /')
	do
		if [ "$("${list_from_datastore_script}" "asset" "root" "${assettype}" | ${WC} -l)" -gt "0" ]
		then
			if [ "$("${is_hardcore_build_script}")" != "1" ]
			then
				status "###################################################################################################################"
				status "=CRITICAL WARNING    CRITICAL WARNING   CRITICAL WARNING   CRITICAL WARNING   CRITICAL WARNING   CRITICAL WARNING="
				status "###################################################################################################################"
				status "Hi Mate, there's some assets in your datastore for this website. They are probably from a previous build"
				status "You have selected a baseline or a virgin build this means existing assets will be deleted."
				status "With this in mind, I will take a safety backup for you of your existing assets. The bucket name of the copy"
				status "Will be displayed which you might want to make a note of for future reference should you need to reinstall the previous"
				status "version."
				status "-------------"
				status "IMPORTANT:FYI"
				status "-------------"
				status "Additional warning, backups of your application sourcode and database stored in your git repository will also be overwritten"
				status "During normal operation of this particular deployment. You might want to CHECK IF YOU HAVE SOURCECODE AND DATABASE BACKUPS"
				status "From previous builds in your git repository that clash with what you are trying to deploy here"
				status "If you are fine with previous builds being overwritten (its a deliberate redeploy of the same application, right on),"
				status "But, if not, proceed with caution. Thanks"
				status "###########################################################################################"
				status "IT IS STRONGLY ADVISED THAT YOU MAKE A SAFETY BACKUP OF THE ASSETS I HAVE DISCOVERED"
				status "DEPENDING ON THE SIZE OF THE ASSETS IN YOUR DATASTORE THIS COULD TAKE SOME TIME TO COMPLETE"
				status "###########################################################################################"
				status "##############################################################################################################################"
				status "ONCE YOU HAVE MADE A SAFETY BACKUP (if needed), press <enter>"
				read response

				status "############################################################################################################################"
				status "I AM ABOUT TO CAUSE YOU A LOT OF PROBLEMS IF IT'S WRONG. ARE YOU 100% SURE?"
				status "Datastore assets bucket $(${ECHO} "${WEBSITE_URL}" | ${SED} 's/\./-/g')-assets-${assettype} is about to be purged/deleted"
				status "############################################################################################################################"
				status "Again you absolutely sure that you want to proceed, destructive action is ahead type exactly 'YES PROCEED' to continue, otherwise I will exit"
				read response
				if [ "${response}" != "YES PROCEED" ]
				then
					"${TOUCH}" /tmp/END_IT_ALL
				fi
			fi
			"${delete_datastore_script}" "asset" "local" "${assettype}"
		fi
	done
fi
