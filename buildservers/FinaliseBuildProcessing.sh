#!/bin/sh
#: Name:        FinaliseBuildProcessing.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (FinaliseBuildProcessing.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       FinaliseBuildProcessing.sh [options]
#:              FinaliseBuildProcessing.sh [-h|--help]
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
list_server_ids_script="${BUILD_HOME}/services/server/ListServerIDs.sh"
number_of_servers_script="${BUILD_HOME}/services/server/NumberOfServers.sh"
get_server_private_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPrivateIPAddresses.sh"
get_server_public_ip_addresses_script="${BUILD_HOME}/services/server/GetServerPublicIPAddresses.sh"

obtain_database_credentials_script="${BUILD_HOME}/helpers/database/ObtainDatabaseCredentials.sh"
set_head_file_script="${BUILD_HOME}/application/SetHeadFile.sh"
check_website_online_status_script="${BUILD_HOME}/helpers/status/CheckWebsiteOnlineStatus.sh"
put_to_datastore_script="${BUILD_HOME}/services/datastore/operations/PutToDatastore.sh"

status () {
        "${log_status_messages_script}" "${1}"
}

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
        "${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
        exit 0
fi

status ""
status ""
status ""
status ""
status ""
status "==========================================================================="
status "======================FINALISING (please wait...) ========================="
status "==========================================================================="

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"
DEPLOYMENT_MODE="$("${get_variable_value_script}" DEPLOYMENT_MODE)"
REGION="$("${get_variable_value_script}" REGION)"
DATABASE_INSTALLATION_TYPE="$("${get_variable_value_script}" DATABASE_INSTALLATION_TYPE)"
DEVELOPMENT="$("${get_variable_value_script}" DEVELOPMENT)"
IN_PARALLEL="$("${get_variable_value_script}" IN_PARALLEL)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
SSH_PORT="$("${get_variable_value_script}" SSH_PORT)"
APPLICATION_LANGUAGE="$("${get_variable_value_script}" APPLICATION_LANGUAGE)"
BUILD_ARCHIVE_CHOICE="$("${get_variable_value_script}" BUILD_ARCHIVE_CHOICE)"
APPLICATION="$("${get_variable_value_script}" APPLICATION)"
WEBSERVER_CHOICE="$("${get_variable_value_script}" WEBSERVER_CHOICE)"
REVERSE_PROXY_WEBSERVER="$("${get_variable_value_script}" REVERSE_PROXY_WEBSERVER)"
PERSIST_ASSETS_TO_DATASTORE="$("${get_variable_value_script}" PERSIST_ASSETS_TO_DATASTORE)"
DNS_CHOICE="$("${get_variable_value_script}" DNS_CHOICE)"
WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"
NO_REVERSE_PROXIES="$("${get_variable_value_script}" NO_REVERSE_PROXIES)"
NO_WEBSERVERS="$("${get_variable_value_script}" NO_WEBSERVERS)"
BUILD_MACHINE_VPC="$("${get_variable_value_script}" BUILD_MACHINE_VPC)"
MULTI_REGION="$("${get_variable_value_script}" MULTI_REGION)"
PRIMARY_REGION="$("${get_variable_value_script}" PRIMARY_REGION)"
AUTHENTICATOR_TYPE="$("${get_variable_value_script}" AUTHENTICATOR_TYPE)"
LOAD_BALANCER="$("${get_variable_value_script}" LOAD_BALANCER)"
DB_IDENTIFIER="$("${get_variable_value_script}" DB_IDENTIFIER)"
DB_PORT="$("${get_variable_value_script}" DB_PORT)"

SERVER_USER="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER)"
SERVER_USER_PASSWORD="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSERPASSWORD)"

CUSTOM_SUDO="DEBIAN_FRONTEND=noninteractive ${ECHO} ${SERVER_USER_PASSWORD} | ${SUDO} -S "

BUILD_KEY="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER}"


enforce_permissions_script="/home/${SERVER_USER}/utilities/security/EnforcePermissions.sh"
install_reverse_proxy_script="/home/${SERVER_USER}/runtime/installedsoftware/InstallReverseProxy.sh"
install_webserver_script="/home/${SERVER_USER}/runtime/installedsoftware/InstallWebserver.sh"
are_assets_mounted_script="/home/${SERVER_USER}/services/datastore/assets/AreAssetsMounted.sh"
check_server_alive_script="/home/${SERVER_USER}/application/monitoring/CheckServerAlive.sh"
is_a_webserver_running_script="/home/${SERVER_USER}/services/webserver/IsAWebserverRunning.sh"
restart_webserver_script="/home/${SERVER_USER}/webserver/RestartWebserver.sh"
install_application_language_script="/home/${SERVER_USER}/runtime/installedsoftware/InstallApplicationLanguage.sh"
initialise_application_configuration_script="/home/${SERVER_USER}/application/configuration/InitialiseApplicationConfiguration.sh"


OPTIONS_AS="-o ConnectTimeout=10 -o ConnectionAttempts=30 -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no "
OPTIONS_WS="-o ConnectTimeout=10 -o ConnectionAttempts=30 -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no "
OPTIONS_DB="-o ConnectTimeout=10 -o ConnectionAttempts=30 -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no "

#Just do some checks to make sure that all the different server types are running correctly
if [ "${DEPLOYMENT_MODE}" = "PRODUCTION" ] && [ "${NO_AUTOSCALERS}" != "0" ] && [ "$("${list_server_ids_script}" "as-${REGION}-${BUILD_IDENTIFIER}")" = "" ]
then
        status "It seems like something is not quite right with the build. The Autoscaler seems not to be running so the website will not function properly."
fi

if [ "$("${list_server_ids_script}" "ws-${REGION}-${BUILD_IDENTIFIER}")" = "" ]
then
        status "It seems like something is not quite right with the build. The webserver seems not to be running so the website will not function properly."
fi

if [ "${DATABASE_INSTALLATION_TYPE}" != "None" ] && [ "$("${list_server_ids_script}" "db-${REGION}-${BUILD_IDENTIFIER}")" = "" ]
then
        status "It seems like something is not quite right with the build. The database seems not to be running so the website will not function properly."
fi

#If this is a PRODUCTION build there's some steps to take to get the active IP addresses for all machine types
if [ "${DEPLOYMENT_MODE}" = "PRODUCTION" ]
then
        no_autoscalers="$("${number_of_servers_script}" "as-${REGION}-${BUILD_IDENTIFIER}" 2>/dev/null)"

        if [ "${IN_PARALLEL}" = "1" ]
        then
                if [ "${no_autoscalers}" = "1" ]
                then
                        if [ "${BUILD_MACHINE_VPC}" = "1" ]
                        then
                                as_active_ip="$("${get_server_private_ip_addresses_script}" "as-${REGION}-${BUILD_IDENTIFIER}")"
                        else
                                as_active_ip="$("${get_server_public_ip_addresses_script}" "as-${REGION}-${BUILD_IDENTIFIER}")"
                        fi
                elif [ "${no_autoscalers}" != "0" ]
                then
                        if [ "${BUILD_MACHINE_VPC}" = "1" ]
                        then
                                as_active_ips="$("${get_server_private_ip_addresses_script}" "as-${REGION}-${BUILD_IDENTIFIER}")"
                        else
                                as_active_ips="$("${get_server_public_ip_addresses_script}" "as-${REGION}-${BUILD_IDENTIFIER}")"
                        fi
                fi
        fi

        if [ "${BUILD_MACHINE_VPC}" = "1" ]
        then
                if [ "${as_active_ip}" = "" ]
                then
                        as_active_ip="$("${get_server_private_ip_addresses_script}" "as-${REGION}-${BUILD_IDENTIFIER}")"
                fi
        elif [ "${as_active_ip}" = "" ]
        then
                as_active_ip="$("${get_server_public_ip_addresses_script}" "as-${REGION}-${BUILD_IDENTIFIER}")"
        fi

        if [ "${no_autoscalers}" = "1" ]
        then
                if [ -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/EMERGENCY_PASSWORD ]
                then
                        if "${SCP}" -q ${OPTIONS_AS} -i "${BUILD_KEY}" -P "${SSH_PORT}" "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/EMERGENCY_PASSWORD" "${SERVER_USER}@${as_active_ip}:/home/${SERVER_USER}/.ssh/EMERGENCY_PASSWORD" 2>/dev/null
                        then
                                "${ECHO}" "Emergency password copied successfully"
                        else
                                SCP_STATUS=$?
                                "${ECHO}" "ERROR: Failed to copy emergency password (SCP exit code: ${SCP_STATUS})"
                                exit "${SCP_STATUS}"
                        fi
                fi
        elif [ "${no_autoscalers}" != "0" ]
        then
                for as_active_ip in ${as_active_ips}
                do
                        if [ -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/EMERGENCY_PASSWORD ]
                        then
                                if "${SCP}" -q ${OPTIONS_AS} -i "${BUILD_KEY}" -P "${SSH_PORT}" "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/EMERGENCY_PASSWORD" "${SERVER_USER}@${as_active_ip}:/home/${SERVER_USER}/.ssh/EMERGENCY_PASSWORD" 2>/dev/null
                                then
                                        "${ECHO}" "Emergency password copied successfully"
                                else
                                        SCP_STATUS=$?
                                        "${ECHO}" "ERROR: Failed to copy EMERGENCY_PASSWORD (exit code: ${SCP_STATUS})"
                                        exit "${SCP_STATUS}"
                                fi
                        fi
                done
        fi
fi

#Tell all the different machine types that the intial build is completed by placing a marker file on the filesystem of each machine type
"${TOUCH}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/INITIAL_BUILD_COMPLETED

if [ "${as_active_ips}" != "" ]
then
        for autoscaler_ip in $("${ECHO}" ${as_active_ips} | "${SED}" 's/:/ /g')
        do
                if [ "${DEPLOYMENT_MODE}" = "PRODUCTION" ]
                then
                        if "${SSH}" -q -p "${SSH_PORT}"  -i "${BUILD_KEY}" ${OPTIONS_AS} "${SERVER_USER}@${as_active_ip}" "${CUSTOM_SUDO} ${TOUCH} /home/${SERVER_USER}/runtime/INITIAL_BUILD_COMPLETED" 2>/dev/null
                        then
                                "${ECHO}" "INITIAL_BUILD_COMPLETED set correctly"
                        else
                                SSH_STATUS=$?
                                "${ECHO}" "ERROR: Failed to create INITIAL_BUILD_COMPLETED (SSH exit code: ${SSH_STATUS})"
                                exit "${SSH_STATUS}"
                        fi
                fi
        done
elif [ "${as_active_ip}" != "" ]
then
        if [ "${DEPLOYMENT_MODE}" = "PRODUCTION" ]
        then
                if "${SSH}" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS_AS} "${SERVER_USER}@${as_active_ip}" "${CUSTOM_SUDO} ${TOUCH} /home/${SERVER_USER}/runtime/INITIAL_BUILD_COMPLETED" 2>/dev/null
                then
                        "${ECHO}" "INITIAL_BUILD_COMPLETED set correctly"
                else
                        SSH_STATUS=$?
                        "${ECHO}" "ERROR: Failed to create INITIAL_BUILD_COMPLETED (SSH exit code: ${SSH_STATUS})"
                        exit "${SSH_STATUS}"
                fi
        fi
fi

#See if we need to know the ip address for a reverse proxy or not
rp_active_ips=""
if [ "${BUILD_MACHINE_VPC}" = "1" ]
then
        if [ "${NO_REVERSE_PROXIES}" != "0" ]
        then
                if [ "${rp_active_ips}" = "" ]
                then
                        rp_active_ips="$("${get_server_private_ip_addresses_script}" "rp-${REGION}-${BUILD_IDENTIFIER}")"
                fi
        fi
elif [ "${rp_active_ips}" = "" ]
then
        rp_active_ips="$("${get_server_public_ip_addresses_script}" "rp-${REGION}-${BUILD_IDENTIFIER}")"
fi

#If the build machine is connect to the VPC then we need the private IP address if it is not then we need the public IP address
if [ "${BUILD_MACHINE_VPC}" = "1" ]
then
        ws_active_ips="$("${get_server_private_ip_addresses_script}" "ws-${REGION}-${BUILD_IDENTIFIER}")"
        rp_ws_active_ips="${ws_active_ips}"
else
        ws_active_ips="$("${get_server_public_ip_addresses_script}" "ws-${REGION}-${BUILD_IDENTIFIER}")"
        rp_ws_active_ips="$("${get_server_private_ip_addresses_script}" "ws-${REGION}-${BUILD_IDENTIFIER}")"
fi

#We are satisfied that all is well so far so lets do a finally battery of tests to be as sure as we can be that we are on our feet
if [ "$(${GREP} "^${WEBSERVER_CHOICE}:source" ${BUILD_HOME}/configuration/software.dat)" != "" ]
then
        status ""
        status "##############################################################################################################################"
        status "Performing system verification checks"
        status "I have been compiling from source code this can be a long process so there might be a pause here whilst I catch up with myself"
        status "##############################################################################################################################"
        status ""
else
        status ""
        status "##############################################################################################################################"
        status "Performing system verification checks"
        status "This should be fairly snappy in most cases. Unless indicated otherwise, any pause more than a few minutes should be investigated"
        status "##############################################################################################################################"
        status ""
fi

# This checks that the application language (most likely PHP) has been installed correctly
if [ "${APPLICATION_LANGUAGE}" != "" ]
then
        status "Checking that ${APPLICATION_LANGUAGE} has fully installed...."
        application_language_installed=""
        while [ "${application_language_installed}" = "" ]
        do
                "${SLEEP}" 1
                for ws_active_ip in ${ws_active_ips}
                do
                        if "${SSH}" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS_WS} "${SERVER_USER}@${ws_active_ip}" "${CUSTOM_SUDO} ${restart_webserver_script}" 2>/dev/null
                        then
                                "${ECHO}" "Successfully restarted webserver"
                        else
                                SSH_STATUS=$?
                                "${ECHO}" "ERROR: Failed to restart webserver (SSH exit code: ${SSH_STATUS})"
                                #exit "${SSH_STATUS}"
                        fi

                        if application_language_installed="$("${SSH}" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS_WS} "${SERVER_USER}@${ws_active_ip}" "/usr/bin/test -f '${install_application_language_script}' && ${ECHO} 'APPLICATION_LANGUAGE'" 2>/dev/null)"
                        then
                                "${ECHO}" "Successfully checked application language installation"
                        else
                                SSH_STATUS=$?
                                "${ECHO}" "ERROR: Failed to check application language installation (SSH exit code: ${SSH_STATUS})"
                                #       exit "${SSH_STATUS}"
                        fi

                        application_language_installed="$(${SSH} -q -p ${SSH_PORT} -i ${BUILD_KEY} ${OPTIONS_WS} ${SERVER_USER}@${ws_active_ip} "/usr/bin/test -f "${install_application_language_script}" && "${ECHO}" 'APPLICATION_LANGUAGE'")"
                        if [ "${application_language_installed}" = "" ]
                        then
                                break
                        fi
                done
        done
fi

#This is where the application is configured either interactively or automatically

interactive="$(${GREP} INTERACTIVE_APPLICATION_INSTALL ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/application/${APPLICATION}.dat | ${AWK} -F':' '{print $NF}')"

if [ "${BUILD_ARCHIVE_CHOICE}" = "virgin" ] && [ "${interactive}" = "yes" ]
then
        status "You are configured to install your ${APPLICATION} application interactively"
        status "The build will pause here until you have interactively completed the installation using your browser at ${WEBSITE_URL} and the below credentials"
        status "IF YOU GET AN ACCESS_DENIED MESSAGE TRY ADDING '_notls' TO THE END OF THE DATABASE USERNAME THAT IS GIVEN BELOW"
        "${obtain_database_credentials_script}" ${BUILD_IDENTIFIER}
else
        status "Checking that the application configuration for ${APPLICATION} has fully installed....this can SOMETIMES take a while (in the order of 5 minutes)"
fi

application_configuration_installed=""
notified=""
while [ "${application_configuration_installed}" = "" ]
do
        "${SLEEP}" 1

        for ws_active_ip in ${ws_active_ips}
        do
                if "${SSH}" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS_WS} "${SERVER_USER}@${ws_active_ip}" "${CUSTOM_SUDO} ${initialise_application_configuration_script}" 2>/dev/null
                then
                        "${ECHO}" "Successfully initialise application configuration"
                else
                        SSH_STATUS=$?
                        "${ECHO}" "ERROR: Failed to initialise application configuration (SSH exit code: ${SSH_STATUS})"
                        exit "${SSH_STATUS}"
                fi

                application_configuration_installed="$(${SSH} -q -p ${SSH_PORT} -i ${BUILD_KEY} ${OPTIONS_WS} ${SERVER_USER}@${ws_active_ip} "/usr/bin/test -f /home/${SERVER_USER}/runtime/INITIAL_CONFIG_SET && "${ECHO}" 'INITIAL_CONFIG_SET'")"

                if application_configuration_installed="$("${SSH}" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS_WS} "${SERVER_USER}@${ws_active_ip}" "/usr/bin/test -f /home/${SERVER_USER}/runtime/INITIAL_CONFIG_SET && ${ECHO} 'INITIAL_CONFIG_SET'" 2>/dev/null)"
                then
                        "${ECHO}" "Successfully checked application configuration"
                else
                        SSH_STATUS=$?
                        "${ECHO}" "ERROR: Failed to check application configuration (SSH exit code: ${SSH_STATUS})"
                        exit "${SSH_STATUS}"
                fi

                if [ "${application_configuration_installed}" = "" ]
                then
                        if [ "$(${ECHO} ${notified} | ${GREP} ${ws_active_ip})" = "" ] || [ "${notified}" = "" ]
                        then
                                notified="${notified} ${ws_active_ip}"

                                if [ "${interactive}" != "yes" ]
                                then
                                        status "I failed in my initial attempt to configure your application, I will keep trying but in the meantime:"
                                        status "The script you will be interested is: "${initialise_application_configuration_script}" on machine with ip address ${ws_active_ip}"
                                        status "I will keep probing if you fix the issue by correcting the mentioned file on the webserver, the build will then continue"
                                fi
                        fi
                        application_configuration_installed=""
                else
                        status "Configuration settings for ${APPLICATION} on machine with ip address ${ws_active_ip} validated and verified successfully"
                        status "Enforcing permissions policy for webserver with ip address ${ws_active_ip}"
                        "${SSH}" -q -p ${SSH_PORT} -i ${BUILD_KEY} ${OPTIONS_WS} ${SERVER_USER}@${ws_active_ip} "${CUSTOM_SUDO} "${enforce_permissions_script}""
                        if "${SSH}" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS_WS} "${SERVER_USER}@${ws_active_ip}" "${CUSTOM_SUDO} ${enforce_permissions_script}"
                        then
                                "${ECHO}" "Successfully enforced permissions"
                        else
                                SSH_STATUS=$?
                                "${ECHO}" "ERROR: Failed to enforce permissions (SSH exit code: ${SSH_STATUS})"
                                exit "${SSH_STATUS}"
                        fi
                fi
        done
done

if [ "${NO_REVERSE_PROXIES}" != "0" ]
then
        #This checks that the reverse proxy webserver itself has been fully installed and is running.
        status "If this blocks forever, what is your firewall set to in ${BUILD_HOME}/configuration/firewall.dat"
        status "Checking that the reverse proxy webserver ${REVERSE_PROXY_WEBSERVER} has fully installed....(this may take a while if compiling from source)"

        while [ "${rp_webserver_installed}" = "" ]
        do
                "${SLEEP}" 1
                for rp_active_ip in ${rp_active_ips}
                do
                        rp_webserver_installed="$(${SSH} -q -p ${SSH_PORT} -i ${BUILD_KEY} ${OPTIONS_WS} ${SERVER_USER}@${rp_active_ip} "/usr/bin/test -f "${install_reverse_proxy_script}" && "${ECHO}" 'REVERSE_PROXY_INSTALLED'")"
                        if rp_webserver_installed="$("${SSH}" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS_WS} "${SERVER_USER}@${rp_active_ip}" "/usr/bin/test -f '${install_reverse_proxy_script}' && ${ECHO} 'REVERSE_PROXY_INSTALLED'" 2>/dev/null)"
                        then
                                "${ECHO}" "Successfully checked reverse proxy installation"
                        else
                                SSH_STATUS=$?
                                "${ECHO}" "ERROR: Failed to check reverse proxy installation (SSH exit code: ${SSH_STATUS})"
                                exit "${SSH_STATUS}"
                        fi
                        if [ "${rp_webserver_installed}" = "" ]
                        then
                                break
                        fi
                done
        done
fi

if [ "${NO_WEBSERVERS}" != "0" ]
then
        #This checks that the webserver itself has been fully installed and is running.
        status "If this blocks forever, what is your firewall set to in ${BUILD_HOME}/configuration/firewall.dat"
        status "Checking that the webserver ${WEBSERVER_CHOICE} has fully installed....(this may take a while, but not forever, if compiling from source)"
        status "If this does block forever please be aware that the application you are installing may have failed its integrity check and to look into that"
        while [ "${webserver_installed}" = "" ]
        do
                "${SLEEP}" 1
                for ws_active_ip in ${ws_active_ips}
                do
                        if webserver_installed="$("${SSH}" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS_WS} "${SERVER_USER}@${ws_active_ip}" "/usr/bin/test -f '${install_webserver_script}' && ${ECHO} 'WEBSERVER_INSTALLED'" 2>/dev/null)"
                        then
                                "${ECHO}" "Successfully checked webserver installation"
                        else
                                SSH_STATUS=$?
                                "${ECHO}" "ERROR: Failed to check webserver installation (SSH exit code: ${SSH_STATUS})"
                                exit "${SSH_STATUS}"
                        fi

                        if [ "${webserver_installed}" = "" ]
                        then
                                break
                        fi
                done
        done
fi

#This checks that our bespoke application (most likely a CMS of some sort) is installed to the best of our knowledge
status "Checking that the bespoke application has been installed...."
bespoke_application_installed=""

while [ "${bespoke_application_installed}" = "" ]
do
        "${SLEEP}" 1
        for ws_active_ip in ${ws_active_ips}
        do
                if bespoke_application_installed="$("${SSH}" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS_WS} "${SERVER_USER}@${ws_active_ip}" "/usr/bin/test -f /home/${SERVER_USER}/runtime/BESPOKE_APPLICATION_INSTALLED && ${ECHO} 'BESPOKE_APPLICATION_INSTALLED'" 2>/dev/null)"
                then
                        "${ECHO}" "Successfully checked bespoke application installation"
                else
                        SSH_STATUS=$?
                        "${ECHO}" "ERROR: Failed to check bespoke application installation (SSH exit code: ${SSH_STATUS})"
                        exit "${SSH_STATUS}"
                fi
                if [ "${bespoke_application_installed}" = "" ]
                then
                        break
                fi
        done
done

#If we are mounting assets into the webroot of our application from the datastore then this checks that they are mounted correctly
if [ "${PERSIST_ASSETS_TO_DATASTORE}" = "1" ]
then
        status "Checking that your assets are mounted..."
        assets_mounted=""
        while [ "${assets_mounted}" = "" ]
        do
                "${SLEEP}" 1
                for ws_active_ip in ${ws_active_ips}
                do
                        assets_mounted="$(${SSH} -q -p ${SSH_PORT} -i ${BUILD_KEY} ${OPTIONS_WS} ${SERVER_USER}@${ws_active_ip} "${CUSTOM_SUDO} "${are_assets_mounted_script}"")" 2>/dev/null
                        if [ "${assets_mounted}" = "" ]
                        then
                                break
                        fi
                done
        done
fi

#This passes a check all the way through to the database via the webserver to check that the communication channels are all working freely
if [ "${DNS_CHOICE}" != "NONE" ]
then
        if [ "${BUILD_ARCHIVE_CHOICE}" != "virgin" ]
        then
                status "Checking that your application is fully responsive...."
                server_alive=""
                while [ "$(${ECHO} ${server_alive} | ${GREP} ALIVE)" = "" ]
                do
                        "${SLEEP}" 1
                        for ws_active_ip in ${ws_active_ips}
                        do
                                if server_alive="$(${SSH} -q -p ${SSH_PORT} -i ${BUILD_KEY} ${OPTIONS_WS} ${SERVER_USER}@${ws_active_ip} "${CUSTOM_SUDO} "${check_server_alive_script}"" 2>/dev/null)"
                                then
                                        "${ECHO}" "Successfully checked whether server is alive"
                                else
                                        SSH_STATUS=$?
                                        "${ECHO}" "ERROR: Failed to check whether server is alive (SSH exit code: ${SSH_STATUS})"
                                        exit "${SSH_STATUS}"
                                fi
                                if [ "$(${ECHO} ${server_alive} | ${GREP} ALIVE)" = "" ]
                                then
                                        server_alive=""
                                fi
                        done
                done
        fi
fi

#If the webserver isn't actually running try and spark it up
if [ "${WEBSERVER_CHOICE}" != "" ]
then
        status "Checking that ${WEBSERVER_CHOICE} is up and running...."
        count="0"
        webserver_running=""
        while [ "${webserver_running}" = "0" ] && [ "${count}" -lt "5" ]
        do
                "${SLEEP}" 5
                count="$((count + 1))"
                status "Webserver not running yet, trying to start the ${WEBSERVER_CHOICE} webserver...this is attempt ${count} of 5"
                for ws_active_ip in ${ws_active_ips}
                do
                        if "${SSH}" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS_WS} "${SERVER_USER}@${ws_active_ip}" "${CUSTOM_SUDO} ${restart_webserver_script}" 2>/dev/null
                        then
                                "${ECHO}" "Successfully restarted webserver"
                        else
                                SSH_STATUS=$?
                                "${ECHO}" "ERROR: Failed to restart webserver (SSH exit code: ${SSH_STATUS})"
                                exit "${SSH_STATUS}"
                        fi
                        if webserver_running="$("${SSH}" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS_WS} "${SERVER_USER}@${ws_active_ip}" "${CUSTOM_SUDO} ${is_a_webserver_running_script}" 2>/dev/null)"
                        then
                                "${ECHO}" "Successfully checked webserver is running"
                        else
                                SSH_STATUS=$?
                                "${ECHO}" "ERROR: Failed to check whether webserver is running (SSH exit code: ${SSH_STATUS})"
                                exit "${SSH_STATUS}"
                        fi
                        if [ "${webserver_running}" = "0" ]
                        then
                                webserver_running="0"
                        fi
                done
        done


        if [ "${count}" = "5" ]
        then
                status "Failed to start the webserver...you might want to take look into why on the webserver and then press <enter> if it is resolved"
                read response
        fi

        if [ "${APPLICATION}" != "none" ]
        then
                #Make an actual attempt to access the website, if this goes through we should consider ourselves fully primed
                . "${set_head_file_script}"

                status "The Website isn't online yet. It can take up to a minute for the software on your machines to settle down post install. I will keep trying...please wait"

                if [ "${NO_REVERSE_PROXIES}" != "0" ]
                then
                        if [ "${LOAD_BALANCER}" = "1" ] && [ "${AUTHENTICATOR_TYPE}" = "basic-auth" ]
                        then
                                ips_to_check="$("${get_server_public_ip_addresses_script}" "rp-${REGION}-${BUILD_IDENTIFIER}" "${CLOUDHOST}")"
                        else
                                ips_to_check="${rp_active_ips}"
                        fi
                else
                        ips_to_check="${ws_active_ips}"
                fi

                online="no"

                while [ "${online}" = "no" ]
                do
                        online="yes"
                        for ip_to_check in ${ips_to_check}
                        do
                                while [ "$("${check_website_online_status_script}" ${ip_to_check}/${headfile})" = "failure" ]
                                do
                                        #This double checks that the webserver came online correctly whilst we test for the website being online
                                        if "${SSH}" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS_WS} "${SERVER_USER}@${ip_to_check}" "${CUSTOM_SUDO} ${restart_webserver_script}" 2>/dev/null
                                        then
                                                "${ECHO}" "Successfully restarted webserver on ${ip_to_check}"
                                        else
                                                SSH_STATUS=$?
                                                "${ECHO}" "ERROR: Failed to restart webserver on ${ip_to_check} (SSH exit code: ${SSH_STATUS})"
                                                exit "${SSH_STATUS}"
                                        fi
                                        online="no"
                                        "${SLEEP}" 5
                                done
                        done
                done
        fi
fi

status "Seeing this message means I am confident that it is 'all systems go' (once all systems go no more capitalism or communism, right?)"

#Tell our infrastructure, 'yes, I am happy that you are up and running and functioning correctly'.
#Other scripts can then check if the build has completed correctly before they action
for ws_active_ip in ${ws_active_ips}
do
        if "${SSH}" -q -p "${SSH_PORT}" -i "${BUILD_KEY}" ${OPTIONS_WS} "${SERVER_USER}@${ws_active_ip}" "${CUSTOM_SUDO} ${TOUCH} /home/${SERVER_USER}/runtime/INSTALLED_SUCCESSFULLY" 2>/dev/null
        then
                "${ECHO}" "Successfully created INSTALLED_SUCCESSFULLY marker on ${ws_active_ip}"
        else
                SSH_STATUS=$?
                "${ECHO}" "ERROR: Failed to create INSTALLED_SUCCESSFULLY marker on ${ws_active_ip} (SSH exit code: ${SSH_STATUS})"
                exit "${SSH_STATUS}"
        fi
done

#Put a marker file in the datastore to say, "right on this is a valid build as far as we know"
"${put_to_datastore_script}" "config" "INSTALLED_SUCCESSFULLY" "root" "local" "no"
status "Build process fully complete"

#Print a final little congratulations message to say the build is good and that the application should now be online
status "$(${DATE})"
status "OK, good news, all done your servers are configured and responsive"
status "If you check with your acceleration/DNS provider, in this case : ${DNS_CHOICE} and once you see ip addresses appear for your domain: ${WEBSITE_URL}"
status "You should shortly be able to navigate to your website in your browser at: https://${WEBSITE_URL}"
status ""
status ""
status "###################################################################################################"
status "Thanks for using our build kit - ANY PROBS, GIVE AT LEAST A COUPLE OF  MINUTES before investigating"
status "###################################################################################################"
