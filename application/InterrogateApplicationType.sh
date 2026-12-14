#!/bin/sh
#: Name:        InterrogateApplicationType.sh
#: Purpose:     This script will work out what Application we are deploying, if any.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InterrogateApplicationType.sh [options]
#:              InterrogateApplicationType.sh [-h|--help]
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

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
get_file_contents_from_repository_script="${BUILD_HOME}/services/git/GetFileContentsFromRepository.sh"
obtain_file_contents_from_datastore_script="${BUILD_HOME}/services/datastore/operations/ObtainFileContentsFromDatastore.sh"

status () {
	"${log_status_messages_script}" "${1}"
}

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

WEBSITE_NAME="$("${get_variable_value_script}" WEBSITE_NAME)"
BUILD_ARCHIVE_CHOICE="$("${get_variable_value_script}" BUILD_ARCHIVE_CHOICE)"
APPLICATION_REPOSITORY_PROVIDER="$("${get_variable_value_script}" APPLICATION_REPOSITORY_PROVIDER)"
APPLICATION_BASELINE_SOURCECODE_REPOSITORY="$("${get_variable_value_script}" APPLICATION_BASELINE_SOURCECODE_REPOSITORY)"
BASELINE_DB_REPOSITORY="$("${get_variable_value_script}" BASELINE_DB_REPOSITORY)"

#If we are a basseline check then we expect to be able to find the baseline repository available
if [ "${BUILD_ARCHIVE_CHOICE}" = "baseline" ]
then
	application=$("${get_file_contents_from_repository_script}" "${APPLICATION_BASELINE_SOURCECODE_REPOSITORY}" "dba.dat")

	if [ "${application}" = "" ]
	then
		status "Sorry, could not find the baseline repository for you application when I was expecting to, will have to exit..."
		exit 1
	else
		status "I have found potentially usable ${application} webroot baseline sourcecode in your ${APPLICATION_REPOSITORY_PROVIDER} application repository"
	fi

	applicationDB=$("${get_file_contents_from_repository_script}" "${BASELINE_DB_REPOSITORY}" "applicationDB.sql" | "${GREP}" 'zzzz' | "${GREP}" 'CREATE TABLE' || true)

	if [ "${applicationDB}" = "" ]
	then
		applicationDB=$("${get_file_contents_from_repository_script}" "${BASELINE_DB_REPOSITORY}" "applicationDB.psql" | "${GREP}" 'zzzz' | "${GREP}" 'CREATE TABLE')
		if [ "${applicationDB}" = "" ]
		then
			status "Sorry, could not find the baseline repository for you application when I was expecting to, will have to exit..."
			exit 1
		else
			db_type="postgres"
		fi
	else
		db_type="mysql"
	fi

	status "I have found potentially usable ${db_type} database baseline sourcecode in your ${APPLICATION_REPOSITORY_PROVIDER} database repository"

	webroot_db_type=$("${get_file_contents_from_repository_script}" "${APPLICATION_BASELINE_SOURCECODE_REPOSITORY}" "dbe.dat")

	if ${PRINTF} '%s\n' "${webroot_db_type}" | "${GREP}" -qw -- "Maria" || "${PRINTF}" '%s\n' "${webroot_db_type}" | "${GREP}" -qw -- "MySQL"
	then
		webroot_db_type="mysql"
	elif ${PRINTF} '%s\n' "${webroot_db_type}" | "${GREP}" -qw -- "Postgres"
	then
		webroot_db_type="postgres"
	else
		status "Could not establish application database type from repository sourcecode"
		exit 1
	fi

	if [ "${db_type}" != "${webroot_db_type}" ]
	then
		status "Mismatch detected between the database type the application webroot thinks it is and what the application database repository thinks it is"
		status "The application webroot is expecting ${db_type} and the webroot database is expecting ${webroot_db_type})"
		exit 1
	else
		status "The database type that the webroot repository ${APPLICATION_BASELINE_SOURCECODE_REPOSITORY} expects matches with what the database repository ${BASELINE_DB_REPOSITORY} expects"
		status "The build assets have been verified suitable for the build to proceed"
	fi
fi

if [ "${BUILD_ARCHIVE_CHOICE}" != "baseline" ] && [ "${BUILD_ARCHIVE_CHOICE}" != "virgin" ]
then
	application="$("${obtain_file_contents_from_datastore_script}" "backup-webroot" "applicationsourcecode.tar.gz" "hourly" | ${TAR} -xzOf - ./dba.dat)"
	if [ "${application}" = "" ]
	then
		status "Sorry, could not find the application type from a webroot backup in your datastore when I was expecting to, will have to exit..."
		exit 1
	else
		status "I have found potentially usable ${application} webroot backup in your provided application datastore"
	fi

	applicationDB="$("${obtain_file_contents_from_datastore_script}" "backup-db" "${WEBSITE_NAME}-DB-backup.tar.gz" "hourly" | ${TAR} -xzOf - | ${AWK} 'BEGIN{IGNORECASE=1} /Dump completed on/,0' | "${GREP}" 'zzzz' | "${GREP}" 'CREATE TABLE' || true)"
	if [ "${applicationDB}" = "" ]
	then
		applicationDB="$("${obtain_file_contents_from_datastore_script}" "backup-db" "${WEBSITE_NAME}-DB-backup.tar.gz" "hourly" | ${TAR} -xzOf - | ${AWK} 'BEGIN{IGNORECASE=1} /PostgreSQL database dump complete/,0' | "${GREP}" 'zzzz' | "${GREP}" 'CREATE TABLE')"
		if [ "${applicationDB}" = "" ]
		then
			status "Sorry, could not find the baseline repository for you application when I was expecting to, will have to exit..."
			exit 1
		else
			db_type="postgres"
		fi
		if [ "${applicationDB}" = "" ]
		then
			status "Sorry, could not find the application database in your datastore when I was expecting to, will have to exit..."
			exit 1
		else
			db_type="postgres"
		fi
	else
		db_type="mysql"
	fi

	status "I have found potentially usable ${db_type} database baseline sourcecode in your ${APPLICATION_REPOSITORY_PROVIDER} database repository"
	status "The build assets have been verified suitable for the build to proceed"

	webroot_db_type="$("${obtain_file_contents_from_datastore_script}" "backup-webroot" "applicationsourcecode.tar.gz" "hourly" | ${TAR} -xzOf - ./dbe.dat)"

	if "${PRINTF}" '%s\n' "${webroot_db_type}" | "${GREP}" -qw -- "Maria" || "${PRINTF}" '%s\n' "${webroot_db_type}" | "${GREP}" -qw -- "MySQL"
	then
		webroot_db_type="mysql"
	elif "${PRINTF}" '%s\n' "${webroot_db_type}" | "${GREP}" -qw -- "Postgres"
	then
		webroot_db_type="postgres"
	else
		status "Could not establish application database type from repository sourcecode"
		exit 1
	fi

	if [ "${db_type}" != "${webroot_db_type}" ]
	then
		status "Mismatch detected between the database type the application webroot thinks it is and what the application database repository thinks it is"
		status "The application webroot is expecting ${db_type} and the webroot database is expecting ${webroot_db_type})"
		exit 1
	else
		status "The database type that the webroot backup expects ${webroot_db_type} matches with what the database backup expects ${db_type}"
	fi
fi
