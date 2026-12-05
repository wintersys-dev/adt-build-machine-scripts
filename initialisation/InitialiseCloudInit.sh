#!/bin/sh
#: Name:        InitialiseCloudInit.sh
#: Purpose:     Configures cloud-init scripts with live data for each active machine type prior to VPS provisioning.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseCloudInit.sh [-h|--help]
#:              Parameters:
#:              None
#:              Environment:
#:              BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:              Dependencies:
#:              - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:              - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:              - ${BUILD_HOME}/initialisation/cloud-init/AuthenticatorCloudInit.sh
#:              - ${BUILD_HOME}/initialisation/cloud-init/AutoscalerCloudInit.sh
#:              - ${BUILD_HOME}/initialisation/cloud-init/ReverseProxyCloudInit.sh
#:              - ${BUILD_HOME}/initialisation/cloud-init/WebserverCloudInit.sh
#:              - ${BUILD_HOME}/initialisation/cloud-init/DatabaseCloudInit.sh
#:              - External binaries: echo, grep, cut, cat, pwd
#:              Exit Codes:
#:              0          All enabled machine cloud-init scripts configured cleanly
#:              1          Layout faults, missing configuration, or cloud-init generation failure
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

# Resolve the build-machine toolkit root directory from the server tracking file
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
	"${ECHO}" "Build root configuration file missing at /home/buildhome.dat" >&2
	exit 1
fi

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
authenticator_cloud_init_script="${BUILD_HOME}/initialisation/cloud-init/AuthenticatorCloudInit.sh"
autoscaler_cloud_init_script="${BUILD_HOME}/initialisation/cloud-init/AutoscalerCloudInit.sh"
reverse_proxy_cloud_init_script="${BUILD_HOME}/initialisation/cloud-init/ReverseProxyCloudInit.sh"
webserver_cloud_init_script="${BUILD_HOME}/initialisation/cloud-init/WebserverCloudInit.sh"
database_cloud_init_script="${BUILD_HOME}/initialisation/cloud-init/DatabaseCloudInit.sh"

# Verify BUILD_HOME is set and points to a valid directory
if [ -z "${BUILD_HOME}" ] || [ ! -d "${BUILD_HOME}" ]
then
	"${ECHO}" "Build-machine toolkit root directory not found at ${BUILD_HOME}" >&2
	exit 1
fi

if [ "$(${PWD})" != "${BUILD_HOME}" ]
then
	cd "${BUILD_HOME}"
fi

status () {
	"${log_status_messages_script}" "${1}"
}

# Extract machine provisioning counts and deployment configuration variables
no_authenticators="$("${get_variable_value_script}" NO_AUTHENTICATORS)"
no_autoscalers="$("${get_variable_value_script}" NO_AUTOSCALERS)"
no_reverse_proxies="$("${get_variable_value_script}" NO_REVERSE_PROXIES)"
no_webservers="$("${get_variable_value_script}" NO_WEBSERVERS)"
db_install_mode="$("${get_variable_value_script}" DB_INSTALL_MODE)"

# Generate cloud-init configurations for each enabled machine role
if [ -n "${no_authenticators}" ] && [ "${no_authenticators}" != "0" ]
then
	status "Initialising cloud-init configuration for authenticator servers"
	"${authenticator_cloud_init_script}"
fi

if [ -n "${no_autoscalers}" ] && [ "${no_autoscalers}" != "0" ]
then
	status "Initialising cloud-init configuration for autoscaler servers"
	"${autoscaler_cloud_init_script}"
fi

if [ -n "${no_reverse_proxies}" ] && [ "${no_reverse_proxies}" != "0" ]
then
	status "Initialising cloud-init configuration for reverse proxy servers"
	"${reverse_proxy_cloud_init_script}"
fi

if [ -n "${no_webservers}" ] && [ "${no_webservers}" != "0" ]
then
	status "Initialising cloud-init configuration for webserver instances"
	"${webserver_cloud_init_script}"
fi

if [ -n "${db_install_mode}" ] && [ "${db_install_mode}" != "0" ]
then
	status "Initialising cloud-init configuration for database servers"
	"${database_cloud_init_script}"
fi

exit 0
