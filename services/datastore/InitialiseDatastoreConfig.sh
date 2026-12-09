#!/bin/sh
#: Name:        InitialiseDatastoreConfig.sh
#: Purpose:     Iterates through pipe-delimited S3 credentials and initialises datastore configurations for each provider.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseDatastoreConfigs.sh
#:              InitialiseDatastoreConfigs.sh [-h|--help]
#:              Parameters:
#:              None
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - LogStatusMessages.sh
#:              - GetVariableValue.sh
#:              - ${BUILD_HOME}/initialisation/InitialiseDatastoreConfig.sh
#:              - External binaries: cat, echo, grep, cut, wc, printf
#:              Exit Codes:
#:              0          All S3 datastore configurations initialised successfully
#:              1          Missing configuration, missing context variables/scripts, or initialisation failure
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
####################################################################################
set -e

# Resolve the toolkit root directory from the system tracking file
if [ -r /home/buildhome.dat ]
then
	BUILD_HOME="$(cat /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi

else
	echo "Application root configuration file missing at /home/buildhome.dat" >&2
	exit 1
fi

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
initialise_datastore_config_script="${BUILD_HOME}/initialisation/InitialiseDatastoreConfig.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

# Route status log entries to the centralized logging utility
status()
{
	"${log_status_messages_script}" "${1}" 2>/dev/null
}

# Validate that the target datastore configuration script exists and is executable
if [ ! -f "${initialise_datastore_config_script}" ] || [ ! -x "${initialise_datastore_config_script}" ]
then
	status "Error: Target script missing or not executable at ${initialise_datastore_config_script}"
	exit 1
fi

# Retrieve pipe-delimited S3 configuration variables
S3_ACCESS_KEY="$("${get_variable_value_script}" S3_ACCESS_KEY)"
S3_SECRET_KEY="$("${get_variable_value_script}" S3_SECRET_KEY)"
S3_LOCATION="$("${get_variable_value_script}" S3_LOCATION)"
S3_HOST_BASE="$("${get_variable_value_script}" S3_HOST_BASE)"

if [ -z "${S3_ACCESS_KEY}" ] || [ -z "${S3_SECRET_KEY}" ] || [ -z "${S3_LOCATION}" ] || [ -z "${S3_HOST_BASE}" ]
then
	status "Error: Failed to fetch required S3 configuration variables (S3_ACCESS_KEY, S3_SECRET_KEY, S3_LOCATION, or S3_HOST_BASE)."
	exit 1
fi

# Count the number of pipe-delimited S3 providers configured
pipe_count="$(${PRINTF} '%s' "${S3_ACCESS_KEY}" | "${GREP}" -Fo '|' | "${WC}" -l || true)"
no_tokens=$((pipe_count + 1))
count=1

# Iterate over each S3 credential set and invoke InitialiseDatastoreConfig.sh
while [ "${count}" -le "${no_tokens}" ]
do
	access_key="$(${PRINTF} '%s\n' "${S3_ACCESS_KEY}" | "${CUT}" -d '|' -f "${count}")"
	secret_key="$(${PRINTF} '%s\n' "${S3_SECRET_KEY}" | "${CUT}" -d '|' -f "${count}")"
	location="$(${PRINTF} '%s\n' "${S3_LOCATION}" | "${CUT}" -d '|' -f "${count}")"
	host_base="$(${PRINTF} '%s\n' "${S3_HOST_BASE}" | "${CUT}" -d '|' -f "${count}")"

	if [ -z "${access_key}" ] || [ -z "${secret_key}" ] || [ -z "${location}" ] || [ -z "${host_base}" ]
	then
		status "Error: Incomplete S3 configuration fields found at index ${count}."
		exit 1
	fi

	status "Initialising S3 datastore configuration ${count} of ${no_tokens} (${host_base})..."
	"${initialise_datastore_config_script}" "${access_key}" "${secret_key}" "${location}" "${host_base}" "${count}"

	count=$((count + 1))
done

status "Success! Initialised ${no_tokens} S3 datastore configuration(s)."
exit 0
