#!/bin/sh
#: Name:        PerformStandardBuildChain.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (PerformStandardBuildChain.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       PerformStandardBuildChain.sh [options]
#:              PerformStandardBuildChain.sh [-h|--help]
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
is_hardcore_build_script="${BUILD_HOME}/helpers/services/IsHardcoreBuild.sh"
build_autoscaler_script="${BUILD_HOME}/buildservers/BuildAutoscaler.sh"
build_authenticator_script="${BUILD_HOME}/buildservers/BuildAuthenticator.sh"
build_reverse_proxy_script="${BUILD_HOME}/buildservers/BuildReverseProxy.sh"
build_webserver_script="${BUILD_HOME}/buildservers/BuildWebserver.sh"
build_database_script="${BUILD_HOME}/buildservers/BuildDatabase.sh"
set_application_config_script="${BUILD_HOME}/application/SetApplicationConfig.sh"
get_server_public_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPublicIPAddresses.sh"
get_server_private_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPrivateIPAddresses.sh"

set -x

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

BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
DEPLOYMENT_MODE="$("${get_variable_value_script}" DEPLOYMENT_MODE)"
BUILD_ARCHIVE_CHOICE="$("${get_variable_value_script}" BUILD_ARCHIVE_CHOICE)"
NO_AUTOSCALERS="$("${get_variable_value_script}" NO_AUTOSCALERS)"
NO_WEBSERVERS="$("${get_variable_value_script}" NO_WEBSERVERS)"
IN_PARALLEL="$("${get_variable_value_script}" IN_PARALLEL)"
BUILD_ARCHIVE_CHOICE="$("${get_variable_value_script}" BUILD_ARCHIVE_CHOICE)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
REGION="$("${get_variable_value_script}" REGION)"
SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"
DB_INSTALL_MODE="$("${get_variable_value_script}" DB_INSTALL_MODE)"
MULTI_REGION="$("${get_variable_value_script}" MULTI_REGION)"
PRIMARY_REGION="$("${get_variable_value_script}" PRIMARY_REGION)"
NO_AUTHENTICATORS="$("${get_variable_value_script}" NO_AUTHENTICATORS)"
NO_REVERSE_PROXIES="$("${get_variable_value_script}" NO_REVERSE_PROXIES)"
SERVER_USER="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER)"

pids=""

#${BUILD_HOME}/buildservers/PreBuildInitialisation.sh

if [ "${DEPLOYMENT_MODE}" = "PRODUCTION" ] && [ "${BUILD_ARCHIVE_CHOICE}" != "virgin" ]
then
	if [ "${NO_AUTOSCALERS}" = "" ]
	then
		status "How many autoscalers do you want to deploy?"

		if [ "$("${is_hardcore_build_script}")" != "1" ]
		then
			read NO_AUTOSCALERS
		fi

		while ! ( [ "${NO_AUTOSCALERS}" -eq "${NO_AUTOSCALERS}" ] 2> /dev/null )
		do
			status "Sorry, invalid input, try again"
			if [ "$("${is_hardcore_build_script}")" != "1" ]
			then
				read NO_AUTOSCALERS
			fi
		done
		if [ "${NO_AUTOSCALERS}" -lt "1" ]
		then
			status "Number of autoscalers can't be less than 1 setting autoscalers to 1"
			status "Press <enter> to accept"

			if [ "$("${is_hardcore_build_script}")" != "1" ]
			then
				read x
			fi
			NO_AUTOSCALERS="1"
		elif [ "${NO_AUTOSCALERS}" -gt "5" ]
		then
			status "Number of autoscalers can't be greater than 5 setting autoscalers to 5"
			status "Press <enter> to accept"

			if [ "$("${is_hardcore_build_script}")" != "1" ]
			then
				read x
			fi
			NO_AUTOSCALERS="5"
		else
			status "Number of autoscalers set to ${NO_AUTOSCALERS}"
			status "Press <enter> to accept"

			if [ "$("${is_hardcore_build_script}")" != "1" ]
			then
				read x
			fi
		fi
	fi
	# If this isn't a parallelised build, then build each machine type sequentially and in turn with no need to wait
	# otherwise if it is a parallelised build type then build all the machine types concurrently and wait for them to build
	if [ "${NO_AUTOSCALERS}" -ne "0" ] && [ "${IN_PARALLEL}" = "0" ]
	then
		tally="0"
		while [ "${tally}" -lt "${NO_AUTOSCALERS}" ]
		do
			tally="`${EXPR} ${tally} + 1`"
			"${build_autoscaler_script}" ${tally}
		done
	elif [ "${NO_AUTOSCALERS}" -ne "0" ] && [ "${IN_PARALLEL}" = "1" ]
	then
		tally="0"
		while [ "${NO_AUTOSCALERS}" -le "5" ] && [ "${tally}" -lt "${NO_AUTOSCALERS}" ]
		do
			tally="`${EXPR} ${tally} + 1`"
			"${build_autoscaler_script}" ${tally} &
			pids="${pids} $!"
			"${SLEEP}" 10
		done
	fi
fi

if [ "${IN_PARALLEL}" = "0" ] && [ "${DEPLOYMENT_MODE}" = "PRODUCTION" ]
then
	if [ "${NO_AUTHENTICATORS}" != "0" ]
	then
		tally="0"
		while [ "${tally}" -lt "${NO_AUTHENTICATORS}" ]
		do
			tally="`${EXPR} ${tally} + 1`"
			"${build_authenticator_script}" ${tally}
			"${SLEEP}" 10
		done
	fi

	if [ "${NO_REVERSE_PROXIES}" != "0" ]
	then
		tally="0"
		while [ "${tally}" -lt "${NO_REVERSE_PROXIES}" ]
		do
			tally="`${EXPR} ${tally} + 1`"
			"${build_reverse_proxy_script}" ${tally}
		done
	fi

	if [ "${NO_WEBSERVERS}" != "0" ]
	then
		tally="0"
		while [ "${tally}" -lt "${NO_WEBSERVERS}" ]
		do
			tally="`${EXPR} ${tally} + 1`"
			"${build_webserver_script}" ${tally}
		done
	fi

	if [ "${DB_INSTALL_MODE}" != "0" ]
	then
		"${build_database_script}"
	fi
elif [ "${IN_PARALLEL}" = "1" ] && [ "${DEPLOYMENT_MODE}" = "PRODUCTION" ]
then

	if [ "${NO_REVERSE_PROXIES}" -ne "0" ]
	then
		tally="0"
		while [ "${NO_REVERSE_PROXIES}" -le "5" ] && [ "${tally}" -lt "${NO_REVERSE_PROXIES}" ]
		do
			tally="`${EXPR} ${tally} + 1`"
			"${build_reverse_proxy_script}" ${tally} &
			pids="${pids} $!"
			"${SLEEP}" 10
		done
	fi

	if [ "${NO_WEBSERVERS}" -ne "0" ]
	then
		tally="0"
		while [ "${tally}" -lt "${NO_WEBSERVERS}" ]
		do
			tally="`${EXPR} ${tally} + 1`"
			"${build_webserver_script}" ${tally} &
			pids="${pids} $!"
			"${SLEEP}" 10
		done
	fi

	if [ "${DB_INSTALL_MODE}" != "0" ]
	then
		"${build_database_script}" &
		pids="${pids} $!"
	fi

	if [ "${NO_AUTHENTICATORS}" != "0" ]
	then
		tally="0"
		while [ "${tally}" -lt "${NO_AUTHENTICATORS}" ]
		do
			tally="`${EXPR} ${tally} + 1`"
			"${build_authenticator_script}" ${tally} &
			pids="${pids} $!"
			"${SLEEP}" 10
		done
	fi
fi

if [ "${IN_PARALLEL}" = "1" ]  && [ "${DEPLOYMENT_MODE}" = "DEVELOPMENT" ]
then

	if [ "${NO_AUTHENTICATORS}" != "0" ]
	then
		tally="0"
		while [ "${tally}" -lt "${NO_AUTHENTICATORS}" ]
		do
			tally="`${EXPR} ${tally} + 1`"
			"${build_authenticator_script}" ${tally} &
			pids="${pids} $!"
			"${SLEEP}" 10
		done
	fi

	if [ "${NO_REVERSE_PROXIES}" -ne "0" ]
	then
		tally="0"
		while [ "${tally}" -lt "${NO_REVERSE_PROXIES}" ]
		do
			tally="`${EXPR} ${tally} + 1`"
			"${build_reverse_proxy_script}" ${tally} &
			pids="${pids} $!"
			"${SLEEP}" 10
		done
	fi

	if [ "${NO_WEBSERVERS}" -ne "0" ]
	then
		tally="0"
		while [ "${tally}" -lt "${NO_WEBSERVERS}" ]
		do
			tally="`${EXPR} ${tally} + 1`"
			"${build_webserver_script}" ${tally} &
			pids="${pids} $!"
			"${SLEEP}" 10
		done
	fi

	if [ "${DB_INSTALL_MODE}" != "0" ]
	then
		"${build_database_script}" &
		pids="${pids} $!"
	fi
fi

# $pids will be empty of its not a parallelised build and this will do nothing if it is a parallelised build then wait on each pid
# when all pids wait condition is satisified, the build will proceed.
for pid in ${pids}
do
	wait ${pid}
done

# And so now we have all the information we need to set the application configuration and store it in the datastore. In particular
# we have the database connection details in all scenarios and so we can set the application's configuration now
if [ "${BUILD_ARCHIVE_CHOICE}" != "virgin" ]
then
	"${set_application_config_script}"
fi

# If the build machine is connected to the VPC then we need the private ip addresses of our machines, if not we need the public ones
if [ "${BUILD_MACHINE_VPC}" = "0" ]
then
	AUTOSCALER_PUBLIC_KEYS="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/autoscaler_keys"
	if [ "${DEPLOYMENT_MODE}" = "PRODUCTION" ] && [ "${NO_AUTOSCALERS}" -gt "1" ]
	then
		as_active_ips="$("${get_server_public_ip_addresses_script}" "as-${REGION}-${BUILD_IDENTIFIER}")"
	elif [ "${DEPLOYMENT_MODE}" = "PRODUCTION" ] && [ "${NO_AUTOSCALERS}" -eq "1" ]
	then
		as_active_ip="$("${get_server_public_ip_addresses_script}" "as-${REGION}-${BUILD_IDENTIFIER}")"
	fi
	ws_active_ip="$("${get_server_public_ip_addresses_script}" "ws-${REGION}-${BUILD_IDENTIFIER}")"
	db_active_ip="$("${get_server_public_ip_addresses_script}" "db-${REGION}-${BUILD_IDENTIFIER}")"
elif [ "${BUILD_MACHINE_VPC}" = "1" ]
then
	if [ "${DEPLOYMENT_MODE}" = "PRODUCTION" ] && [ "${NO_AUTOSCALERS}" -gt "1" ]
	then
		as_active_ips="$("${get_server_private_ip_addresses_script}" "as-${REGION}-${BUILD_IDENTIFIER}")"
	elif [ "${DEPLOYMENT_MODE}" = "PRODUCTION" ] && [ "${NO_AUTOSCALERS}" -eq "1" ]
	then
		as_active_ip="$("${get_server_private_ip_addresses_script}" "as-${REGION}-${BUILD_IDENTIFIER}")"
	fi
	ws_active_ip="$("${get_server_private_ip_addresses_script}" "ws-${REGION}-${BUILD_IDENTIFIER}")"
	db_active_ip="$("${get_server_private_ip_addresses_script}" "db-${REGION}-${BUILD_IDENTIFIER}")"
fi

# Simply report that so far, so good
if [ "${DEPLOYMENT_MODE}" = "PRODUCTION" ]
then
	built_servers=""
	if [ "${NO_AUTHENTICATORS}" != "0" ]
	then
		built_servers="Authentication Server(s)"
	fi
	if [ "${NO_REVERSE_PROXIES}" != "0" ]
	then
		built_servers="${built_servers} Reverse Proxy Server(s)"
	fi
	if [ "${NO_AUTOSCALERS}" != "0" ]
	then
		built_servers="${built_servers} Autoscalers(s)"
	fi
	if [ "${NO_WEBSERVERS}" != "0" ]
	then
		built_servers="${built_servers} Webserver(s)"
	fi
	status "${built_servers} and Database built correctly....."
elif [ "${DEPLOYMENT_MODE}" = "DEVELOPMENT" ]
then
	status "Webserver and Database built correctly....."
fi

# And adjust the build machine firewall just as a routine process
if [ ! -f /root/FIRST_EVER_BUILD ]
then
	"${TOUCH}" /root/FIRST_EVER_BUILD
	"${TOUCH}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/PRIME_FIREWALL
fi
#${BUILD_HOME}/services/security/firewall/AdjustBuildMachineFirewall.sh

export CLOUDHOST="${cloudhost_holder}"

##Do the build finalisation procedures
#${BUILD_HOME}/buildservers/FinaliseBuildProcessing.sh
