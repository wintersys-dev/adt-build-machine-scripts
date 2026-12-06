#!/bin/sh
#: Name:        SetApplicationConfig.sh
#: Purpose:     This sets up the database credentials and some other configuration
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       SetApplicationConfig.sh [options]
#:              SetApplicationConfig.sh [-h|--help]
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
set_variable_value_script="${BUILD_HOME}/helpers/services/SetVariableValue.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

WEBSITE_PASSWORD="$("${get_variable_value_script}" 'S3_ACCESS_KEY' | "${HEAD}" -c 12)"
WEBSITE_URL="$("${get_variable_value_script}" 'WEBSITE_URL')"
APPLICATION="$("${get_variable_value_script}" 'APPLICATION')"
CLOUDHOST="$("${get_variable_value_script}" 'CLOUDHOST')"
BUILD_IDENTIFIER="$("${get_variable_value_script}" 'BUILD_IDENTIFIER')"

if [ ! -d  ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application ]
then
	"${MKDIR}" -p ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application
fi

"${CP}" ${BUILD_HOME}/application/php/cms/${APPLICATION}/descriptor.dat ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat

"${SED}" -i "s/XXXXAPPLICATION_USERNAMEXXXX/${DB_USERNAME}/" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat
"${SED}" -i "s/XXXXAPPLICATION_PASSWORDXXXX/${DB_PASSWORD}/" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat
"${SED}" -i "s/XXXXAPPLICATION_DATABASEXXXX/${DB_NAME}/" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat
"${SED}" -i "s/XXXXWEBSITE_PASSWORDXXXX/${WEBSITE_PASSWORD}/" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat
"${SED}" -i "s/XXXXWEBSITE_URLXXXX/${WEBSITE_URL}/" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat

"${SED}" -i "s/XXXXHASH_SALTXXXX/$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-32)/" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat

webroot_directory="$(${GREP} "^WEBROOT_DIRECTORY" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat | ${AWK} -F':' '{print $NF}')"
"${SED}" -i "s;XXXXWEBROOT_DIRECTORYXXXX;${webroot_directory};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat

webroot_subdirectory="$(${GREP} "^WEBROOT_SUBDIRECTORY" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat | ${AWK} -F':' '{print $NF}')"

if [ "${websroot_subdirectory}" = "" ]
then
	webroot_subdirectory="web"
fi

"${SED}" -i "s;XXXXWEBROOT_SUBDIRECTORYXXXX;${webroot_subdirectory};g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat

# The application can override the system wide value for the PHP version you might want to do this if an application is behind on PHP version updates
# and a particular application needs an older version of PHP then you want to set by default in your template/StackScript
php_version="$(${GREP} "^PHP_VERSION" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat | ${AWK} -F':' '{print $NF}')"

if [ "${php_version}" != "" ]
then
	"${set_variable_value_script}" "PHP_VERSION=${php_version}"
fi

BUILD_ARCHIVE_CHOICE="$("${get_variable_value_script}" BUILD_ARCHIVE_CHOICE)"
interactive="$(${GREP} "^INTERACTIVE_APPLICATION_INSTALL" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat | ${AWK} -F':' '{print $NF}')"

if [ "${BUILD_ARCHIVE_CHOICE}" != "virgin" ] && [ "${interactive}" = "yes" ]
then
	"${SED}" -i "s/^INTERACTIVE_APPLICATION_INSTALL.*/INTERACTIVE_APPLICATION_INSTALL:no/g" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat
fi
