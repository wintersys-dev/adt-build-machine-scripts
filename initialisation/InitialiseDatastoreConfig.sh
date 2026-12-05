#!/bin/sh
#: Name:        InitialiseDatastoreConfig.sh
#: Purpose:     Initialises S3 datastore client configuration files (s3cmd, s5cmd, rclone), verifies connectivity, and cleans stale buckets.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseDatastoreConfig.sh
#:              Parameters:  Nonde
#:              Environment:
#:              BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:              Dependencies:
#:              - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:              - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:              - ${BUILD_HOME}/configuration/software.dat
#:              - ${BUILD_HOME}/initialisation/datastore/configfiles/s3-cfg.tmpl
#:              - ${BUILD_HOME}/initialisation/datastore/configfiles/rclone-cfg.tmpl
#:              - ${BUILD_HOME}/services/datastore/operations/MountDatastore.sh
#:              - ${BUILD_HOME}/services/datastore/operations/DeleteDatastore.sh
#:              - ${BUILD_HOME}/services/datastore/operations/ListDatastore.sh
#:              - ${BUILD_HOME}/services/datastore/operations/DeleteFromDatastore.sh
#:              - External binaries: echo, grep, cut, cat, pwd, rm, cp, sed, mkdir, touch, awk
#:              Exit Codes:
#:              0          Datastore client configured, verified, and initialised cleanly
#:              1          Layout faults, missing credentials/templates, user abort, or datastore connectivity failure
#:              InitialiseDatastoreConfig.sh [-h|--help]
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
mount_datastore_script="${BUILD_HOME}/services/datastore/operations/MountDatastore.sh"
delete_datastore_script="${BUILD_HOME}/services/datastore/operations/DeleteDatastore.sh"
list_datastore_script="${BUILD_HOME}/services/datastore/operations/ListDatastore.sh"
delete_from_datastore_script="${BUILD_HOME}/services/datastore/operations/DeleteFromDatastore.sh"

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

# Extract datastore and deployment configuration variables
s3_access_key="$("${get_variable_value_script}" S3_ACCESS_KEY)"
s3_secret_key="$("${get_variable_value_script}" S3_SECRET_KEY)"
s3_location="$("${get_variable_value_script}" S3_LOCATION)"
s3_host_base="$("${get_variable_value_script}" S3_HOST_BASE)"
website_url="$("${get_variable_value_script}" WEBSITE_URL)"
multi_region="$("${get_variable_value_script}" MULTI_REGION)"
no_authenticators="$("${get_variable_value_script}" NO_AUTHENTICATORS)"
primary_region="$("${get_variable_value_script}" PRIMARY_REGION)"
count="1"

# Parse optional positional overrides
#if [ -n "${1}" ]
#then
#        case "${1}" in
#                *[!0-9]*)
#                        s3_access_key="${1}"
#                        ;;
#                *)
#                        count="${1}"
#                        ;;
#        esac
#fi

#if [ -n "${2}" ]
#then
#        s3_secret_key="${2}"
#fi

#if [ -n "${3}" ]
#then
#        s3_location="${3}"
#fi

#if [ -n "${4}" ]
#then
#        s3_host_base="${4}"
#fi

#if [ -n "${5}" ]
#then
#        count="${5}"
#fi

status ""
status "##############################"
status "Configuring datastore tools..."
status "##############################"
software_dat="${BUILD_HOME}/configuration/software.dat"

# Configure s3cmd when enabled
if "${GREP}" -q '^DATASTORETOOL:.*s3cmd' "${software_dat}"
then
	if [ -z "${s3_access_key}" ]
	then
		status "Couldn't find the access key for your datastore, can't go on without it, will have to exit"
		exit 1
	fi

	if [ -z "${s3_secret_key}" ]
	then
		status "Couldn't find the secret key for your datastore, can't go on without it, will have to exit"
		exit 1
	fi

	if [ -z "${s3_location}" ]
	then
		status "Couldn't find the location parameter for your datastore, can't go on without it, will have to exit"
		exit 1
	fi

	if [ -z "${s3_host_base}" ]
	then
		status "Couldn't find the hostbase parameter for your datastore, can't go on without it, will have to exit"
		exit 1
	fi

	tmpl_file="${BUILD_HOME}/initialisation/datastore/configfiles/s3-cfg.tmpl"
	if [ ! -f "${tmpl_file}" ]
	then
		status "Datastore template missing at ${tmpl_file}"
		exit 1
	fi

	"${RM}" -f "${BUILD_HOME}/.s3cfg-${count}" "/root/.s3cfg-${count}"
	"${CP}" "${tmpl_file}" "${BUILD_HOME}/.s3cfg-${count}"

	"${SED}" -i "s|XXXXACCESSKEYXXXX|${s3_access_key}|g" "${BUILD_HOME}/.s3cfg-${count}"
	"${SED}" -i "s|XXXXSECRETKEYXXXX|${s3_secret_key}|g" "${BUILD_HOME}/.s3cfg-${count}"
	"${SED}" -i "s|XXXXLOCATIONXXXX|${s3_location}|g" "${BUILD_HOME}/.s3cfg-${count}"
	"${SED}" -i "s|XXXXHOSTBASEXXXX|${s3_host_base}|g" "${BUILD_HOME}/.s3cfg-${count}"

	if ! "${GREP}" -q '^alias s3cmd=' /root/.bashrc
	then
		"${ECHO}" "alias s3cmd='/usr/bin/s3cmd --config=/root/.s3cfg-1 --host=https://${s3_host_base} '" >> /root/.bashrc
	fi

	"${CP}" "${BUILD_HOME}/.s3cfg-${count}" "/root/.s3cfg-${count}"
fi

# Configure s5cmd when enabled
if "${GREP}" -q '^DATASTORETOOL:.*s5cmd' "${software_dat}"
then
	if [ -z "${s3_access_key}" ]
	then
		status "Couldn't find the access key for your datastore, can't go on without it, will have to exit"
		exit 1
	fi

	if [ -z "${s3_secret_key}" ]
	then
		status "Couldn't find the secret key for your datastore, can't go on without it, will have to exit"
		exit 1
	fi

	if [ -z "${s3_host_base}" ]
	then
		status "Couldn't find the hostbase parameter for your datastore, can't go on without it, will have to exit"
		exit 1
	fi

	"${RM}" -f "${BUILD_HOME}/.s5cfg-${count}" "/root/.s5cfg-${count}"

	{
		"${ECHO}" "[default]"
		"${ECHO}" "aws_access_key_id = ${s3_access_key}"
		"${ECHO}" "aws_secret_access_key = ${s3_secret_key}"
		"${ECHO}" "host_base = ${s3_host_base}"
		} > "${BUILD_HOME}/.s5cfg-${count}"

		if ! "${GREP}" -q '^alias s5cmd=' /root/.bashrc
		then
			s5_endpoint="$(${ECHO} "${s3_host_base}" | ${AWK} -F'|' '{print $1}')"
			"${ECHO}" "alias s5cmd='/usr/bin/s5cmd --credentials-file /root/.s5cfg-1 --endpoint-url https://${s5_endpoint} '" >> /root/.bashrc
		fi

		"${CP}" "${BUILD_HOME}/.s5cfg-${count}" "/root/.s5cfg-${count}"
	fi

	# Configure rclone when enabled
	if "${GREP}" -q '^DATASTORETOOL:.*rclone' "${software_dat}"
	then
		if [ -z "${s3_access_key}" ]
		then
			status  "Couldn't find the S3_ACCESS_KEY setting"
			exit 1
		fi

		if [ -z "${s3_secret_key}" ]
		then
			status "Couldn't find the S3_SECRET_KEY setting"
			exit 1
		fi

		if [ -z "${s3_location}" ]
		then
			status "Couldn't find the S3_LOCATION setting"
			exit 1
		fi

		if [ -z "${s3_host_base}" ]
		then
			status "Couldn't find the S3_HOST_BASE setting"
			exit 1
		fi

		tmpl_file="${BUILD_HOME}/initialisation/datastore/configfiles/rclone-cfg.tmpl"
		if [ ! -f "${tmpl_file}" ]
		then
			status "Datastore template missing at ${tmpl_file}"
			exit 1
		fi

		"${RM}" -f "${BUILD_HOME}/.rclone.cfg-${count}"
		"${CP}" "${tmpl_file}" "${BUILD_HOME}/.rclone.cfg-${count}"

		"${SED}" -i "s|XXXXACCESSKEYXXXX|${s3_access_key}|g" "${BUILD_HOME}/.rclone.cfg-${count}"
		"${SED}" -i "s|XXXXSECRETKEYXXXX|${s3_secret_key}|g" "${BUILD_HOME}/.rclone.cfg-${count}"
		"${SED}" -i "s|XXXXLOCATIONXXXX|${s3_location}|g" "${BUILD_HOME}/.rclone.cfg-${count}"
		"${SED}" -i "s|XXXXHOSTBASEXXXX|${s3_host_base}|g" "${BUILD_HOME}/.rclone.cfg-${count}"

		if ! "${GREP}" -q '^alias rclone=' /root/.bashrc
		then
			rclone_endpoint="$(${ECHO} "${s3_host_base}" | ${AWK} -F'|' '{print $1}')"
			"${ECHO}" "alias rclone='/usr/bin/rclone --config /root/.config/rclone/rclone.conf-1 --s3-endpoint https://${rclone_endpoint} '" >> /root/.bashrc
		fi

		"${MKDIR}" -p /root/.config/rclone "${BUILD_HOME}/.config/rclone"
		"${CP}" "${BUILD_HOME}/.rclone.cfg-${count}" "/root/.config/rclone/rclone.conf-${count}"
		"${CP}" "${BUILD_HOME}/.rclone.cfg-${count}" "${BUILD_HOME}/.config/rclone/rclone.conf-${count}"
	fi
	# Verify datastore access using a temporary ad-hoc bucket
	set +e
	"${mount_datastore_script}" "ad-hoc" "local" "1$$agile" 3>&1 2>/dev/null
	mount_status="$?"
	"${delete_datastore_script}" "ad-hoc" "local" "1$$agile" 3>&1 2>/dev/null
	delete_status="$?"
	set -e

	if [ "${mount_status}" -ne 0 ] || [ "${delete_status}" -ne 0 ]
	then
		status "I can't access your datastore, it isn't possible to continue. Please check the following settings in the template you are using:"
		stauts "S3_ACCESS_KEY,S3_SECRET_KEY,S3_LOCATION and S3_HOST_BASE"
		exit 1
	fi

	# Handle multi-region primary datastore reset with user confirmation
	if [ "${multi_region}" = "1" ] && [ "${primary_region}" = "1" ]
	then
		set +e
		"${list_datastore_script}" "multi-region"
		mr_list_status="$?"
		set -e

		if [ "${mr_list_status}" -ne 1 ]
		then
			status "####################HALT################################"
			status "You are deploying a primary region, are you sure as I am about to delete existing multi-region"
			status "credentials and any existing primary region configuration are you sure 100%? (Y|y), anything else to exit"
			status "####################HALT###############################"
			read -r response
			if [ "${response}" != "Y" ] && [ "${response}" != "y" ]
			then
				status "Primary region multi-region reset aborted by user"
				exit 1
			fi
			"${delete_from_datastore_script}" "multi-region" "delete-all" "distributed"
		else
			"${mount_datastore_script}" "multi-region" "distributed"
		fi
	fi

	# Clean stale single-region / primary-region configuration and distributed state buckets
	if [ "${multi_region}" = "0" ] || { [ "${multi_region}" = "1" ] && [ "${primary_region}" = "1" ]; }
	then
		website_url_token="$(${ECHO} "${website_url}-config" | ${SED} 's|\.|\\-|g').*"
		set +e
		bucket_list="$("${list_datastore_script}" "all" | ${GREP} -oE "${website_url_token}[^[:space:]]+")"
		set -e

		for bucket in ${bucket_list}
		do
			additional_specifier="$(${ECHO} "${bucket}" | ${AWK} -F'-' '{print $NF}')"
			"${delete_datastore_script}" "config" "local" "${additional_specifier}"
		done

		for dist_ds in \
		"firewall-auth-laptop-ips" \
		"firewall-emailed-links" \
		"basic-auth-credentials" \
		"whitelist-auth-laptop-ips" \
		"wire-guard" \
		"wire-guard-emails" \
		"wire-guard-emailed-links"
		do
			set +e
			"${list_datastore_script}" "${dist_ds}"
			ds_list_status="$?"
			set -e

			if [ "${ds_list_status}" -ne 1 ]
			then
				"${delete_from_datastore_script}" "${dist_ds}" "root" "distributed"
			fi
		done
	fi

	# Clean stale authentication server config buckets when authenticators are enabled
	if [ -n "${no_authenticators}" ] && [ "${no_authenticators}" != "0" ]
	then
		auth_website_url="$("${get_variable_value_script}" AUTH_SERVER_URL)"
		auth_url_token="$(${ECHO} "${auth_website_url}-config" | ${SED} 's|\.|\\-|g').*"
		set +e
		auth_bucket_list="$("${list_datastore_script}" "all" | ${GREP} -oE "${auth_url_token}[^[:space:]]+")"
		set -e

		for bucket in ${auth_bucket_list}
		do
			additional_specifier="$(${ECHO} "${bucket}" | ${AWK} -F'-' '{print $NF}')"
			"${delete_datastore_script}" "config" "local" "${additional_specifier}"
		done
	fi

	exit 0
