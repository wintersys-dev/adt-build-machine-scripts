#!/bin/sh
#: Name:        InitialiseNewSSLCertificate.sh
#: Purpose:     Provisions, validates, and stores SSL certificates in the datastore when missing or near expiration.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseNewSSLCertificate.sh [auth] [wireguard]
#:              InitialiseNewSSLCertificate.sh [-h|--help]
#:              Parameters:
#:              $1         [Optional] Authentication server mode flag ("yes" or "no").
#:              $2         [Optional] WireGuard reverse-proxy mode flag (e.g. "wire-guard").
#:              Environment:
#:              BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:              website_url Optional inherited target URL override ("none" forces regeneration)
#:              Dependencies:
#:              - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:              - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:              - ${BUILD_HOME}/services/datastore/operations/MountDatastore.sh
#:              - ${BUILD_HOME}/services/datastore/operations/ListFromDatastore.sh
#:              - ${BUILD_HOME}/services/datastore/operations/GetFromDatastore.sh
#:              - ${BUILD_HOME}/services/datastore/operations/PutToDatastore.sh
#:              - ${BUILD_HOME}/services/datastore/operations/MoveDatastoreObject.sh
#:              - ${BUILD_HOME}/services/security/ssl/ProvisionAndArrangeSSLCertificate.sh
#:              - ${BUILD_HOME}/services/email/SendEmail.sh
#:              - External binaries: echo, grep, cut, cat, pwd, awk, sed, mkdir, mv, rm, touch, diff, openssl
#:              Exit Codes:
#:              0          Existing valid certificate reused, new certificate provisioned/stored cleanly, or skipped
#:              1          Layout faults, missing configuration, or certificate provisioning/verification failure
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
list_from_datastore_script="${BUILD_HOME}/services/datastore/operations/ListFromDatastore.sh"
get_from_datastore_script="${BUILD_HOME}/services/datastore/operations/GetFromDatastore.sh"
put_to_datastore_script="${BUILD_HOME}/services/datastore/operations/PutToDatastore.sh"
provision_and_arrange_ssl_certificate_script="${BUILD_HOME}/services/security/ssl/ProvisionAndArrangeSSLCertificate.sh"
move_datastore_object_script="${BUILD_HOME}/services/datastore/operations/MoveDatastoreObject.sh"
send_email_script="${BUILD_HOME}/services/email/SendEmail.sh"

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

auth="${1}"
wireguard="${2}"
# Exit early if invoked for wire-guard mode when AUTHENTICATOR_TYPE does not match
if [ "${wireguard}" = "wire-guard" ]
then
	authenticator_type="$("${get_variable_value_script}" AUTHENTICATOR_TYPE)"
	if [ "${authenticator_type}" != "wire-guard" ]
	then
		exit 0
	fi
fi

# Extract build and SSL configuration variables
ssl_generation_method="$("${get_variable_value_script}" SSL_GENERATION_METHOD)"
cloudhost="$("${get_variable_value_script}" CLOUDHOST)"
build_identifier="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
dns_choice="$("${get_variable_value_script}" DNS_CHOICE)"
datastore_identifier="ssl"
config_datastore_identifier="config"

if [ -n "${website_url}" ] && [ "${website_url}" != "none" ]
then
	target_website_url="${website_url}"
else
	target_website_url="$("${get_variable_value_script}" WEBSITE_URL)"
fi

# Adjust datastore and URL for WireGuard reverse-proxy mode
if [ "${authenticator_type}" = "wire-guard" ] && [ "${auth}" = "no" ] && [ "${wireguard}" = "wire-guard" ]
then
	datastore_identifier="wireguard-rp-ssl"
	target_website_url="$(${ECHO} "${target_website_url}" | ${SED} 's/-protected//g')"
fi

# Override datastore and DNS parameters for dedicated authentication server mode
if [ "${auth}" = "yes" ]
then
	datastore_identifier="auth-ssl"
	config_datastore_identifier="auth-config"
	target_website_url="$("${get_variable_value_script}" AUTH_SERVER_URL)"
	dns_choice="$("${get_variable_value_script}" AUTH_DNS_CHOICE)"
fi

ssl_dir="${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}/ssl/${dns_choice}/${service_token}/${target_website_url}"
fullchain_file="${ssl_dir}/fullchain.pem"
privkey_file="${ssl_dir}/privkey.pem"
verify_dir="${ssl_dir}/verify"
generate_new="0"

"${mount_datastore_script}" "${datastore_identifier}" "local"

ds_fullchain="$("${list_from_datastore_script}" "${datastore_identifier}" "fullchain.pem")"
ds_privkey="$("${list_from_datastore_script}" "${datastore_identifier}" "privkey.pem")"

# Check datastore or local runtime cache for existing certificates
if { [ -n "${ds_fullchain}" ] && [ -n "${ds_privkey}" ]; } || { [ -f "${fullchain_file}" ] && [ -f "${privkey_file}" ]; }
then
	if [ ! -d "${ssl_dir}" ]
	then
		"${MKDIR}" -p "${ssl_dir}"
	fi

	# Prefer datastore copies over local runtime files when present
	if [ -n "${ds_fullchain}" ] && [ -n "${ds_privkey}" ]
	then
		status "Found existing SSL certificates in the datastore for website url ${target_website_url} trying to use those to save time and reissuance"
		if [ ! -f "${fullchain_file}" ]
		then
			"${get_from_datastore_script}" "${datastore_identifier}" "fullchain.pem" "${ssl_dir}"
		fi

		if [ ! -f "${privkey_file}" ]
		then
			"${get_from_datastore_script}" "${datastore_identifier}" "privkey.pem" "${ssl_dir}"
		fi
	fi

	status "Checking that current certificate is not expired"
	if [ -s "${fullchain_file}" ] && [ -s "${privkey_file}" ]
	then
		# openssl x509 -checkend 604800 exits non-zero if certificate expires within 30 days (2592000s)
		set +e
		"${OPENSSL}" x509 -checkend 2592000 -noout -in "${fullchain_file}" >/dev/null 2>&1
		cert_valid="$?"
		set -e

		if [ "${cert_valid}" -ne 0 ]
		then
			status "Taking action, existing certificate is expired (has 7 days or less left on its validity)"
			"${MV}" "${fullchain_file}" "${fullchain_file}.$$.old"
			"${MV}" "${privkey_file}" "${privkey_file}.$$.old"
			generate_new="1"
		else
			status "Existing certificate found to be valid, no action necessary, reusing it"
		fi
	else
		status "Valid certificate not found will attempt to generate a new one"
		generate_new="1"
	fi
fi
# Force regeneration if explicitly requested or files are missing/empty; otherwise sync valid certs to datastore
if [ "${website_url}" = "none" ] || [ ! -s "${fullchain_file}" ] || [ ! -s "${privkey_file}" ]
then
	generate_new="1"
else
	"${put_to_datastore_script}" "${datastore_identifier}" "${fullchain_file}" "root" "local" "no"
	"${put_to_datastore_script}" "${datastore_identifier}" "${privkey_file}" "root" "local" "no"
	"${put_to_datastore_script}" "${config_datastore_identifier}" "${privkey_file}" "ssl/${target_website_url}/" "local" "no"
	"${put_to_datastore_script}" "${config_datastore_identifier}" "${fullchain_file}" "ssl/${target_website_url}/" "local" "no"
fi

# Provision and verify a new SSL certificate when required
if [ "${generate_new}" = "1" ]
then

	if [ ! -x "${provision_and_arrange_ssl_certificate_script}" ]
	then
		"${ECHO}" "Error: SSL provisioning script missing or not executable at ${provision_and_arrange_ssl_certificate_script}" >&2
		exit 1
	fi

	"${provision_and_arrange_ssl_certificate_script}" "${target_website_url}" "${auth}"

	if [ "${ssl_generation_method}" = "AUTOMATIC" ] && [ -s "${fullchain_file}" ] && [ -s "${privkey_file}" ]
	then
		"${CAT}" "${fullchain_file}" >> "${privkey_file}"
	fi

	if [ ! -d "${verify_dir}" ]
	then
		"${MKDIR}" -p "${verify_dir}"
	fi

	if [ -s "${fullchain_file}" ] && [ -s "${privkey_file}" ]
	then
		"${RM}" -f "${verify_dir}/privkey.pem" "${verify_dir}/fullchain.pem"

		"${put_to_datastore_script}" "${config_datastore_identifier}" "${privkey_file}" "ssl/${target_website_url}/" "local" "no"
		"${put_to_datastore_script}" "${config_datastore_identifier}" "${fullchain_file}" "ssl/${target_website_url}/" "local" "no"
		"${get_from_datastore_script}" "${config_datastore_identifier}" "ssl/${target_website_url}/privkey.pem" "${verify_dir}"
		"${get_from_datastore_script}" "${config_datastore_identifier}" "ssl/${target_website_url}/fullchain.pem" "${verify_dir}"

		if ! "${DIFF}" -q "${verify_dir}/privkey.pem" "${privkey_file}" >/dev/null 2>&1
		then
			status "SSL Certificate Verification failed for ${privkey_file}"
			"${TOUCH}" /tmp/END_IT_ALL
		fi

		if ! "${DIFF}" -q "${verify_dir}/fullchain.pem" "${fullchain_file}" >/dev/null 2>&1
		then
			status "SSL Certificate Verification failed for ${fullchain_file}"
			"${TOUCH}" /tmp/END_IT_ALL
		fi

		"${RM}" -f "${verify_dir}/privkey.pem" "${verify_dir}/fullchain.pem"

		status "SSL Certificates successfully validated"
		status "Putting SSL Certificates into the datastore"

		if [ -n "$("${list_from_datastore_script}" "${datastore_identifier}" "fullchain.pem")" ] && [ -n "$("${list_from_datastore_script}" "${datastore_identifier}" "privkey.pem")" ]
		then
			"${move_datastore_object_script}" "${datastore_identifier}" "fullchain.pem" "fullchain.pem.$$.old" "local"
			"${move_datastore_object_script}" "${datastore_identifier}" "privkey.pem" "privkey.pem.$$.old" "local"
		fi

		"${put_to_datastore_script}" "${datastore_identifier}" "${fullchain_file}" "root" "local" "no"
		"${put_to_datastore_script}" "${datastore_identifier}" "${privkey_file}" "root" "local" "no"

		if [ -z "$("${list_from_datastore_script}" "${datastore_identifier}" "fullchain.pem")" ] || [ -z "$("${list_from_datastore_script}" "${datastore_identifier}" "privkey.pem")" ]
		then
			if [ -n "$("${list_from_datastore_script}" "${datastore_identifier}" "fullchain.pem.$$.old")" ] && [ -n "$("${list_from_datastore_script}" "${datastore_identifier}" "privkey.pem.$$.old")" ]
			then
				"${move_datastore_object_script}" "${datastore_identifier}" "fullchain.pem.$$.old" "fullchain.pem"
				"${move_datastore_object_script}" "${datastore_identifier}" "privkey.pem.$$.old" "privkey.pem"
			fi
		else
			"${send_email_script}" "NEW SSL CERTIFICATE PUT IN DATASTORE" "SSL Certificate successfully provisioned/generated" "INFO"
		fi
	else
		"${send_email_script}" "SSL CERTIFICATE NOT SUCCESSFULLY GENERATED" "SSL Certificate not successfully provisioned/generated" "ERROR"
		status "SSL Certificate not successfully provisioned/generated"
		"${TOUCH}" /tmp/END_IT_ALL
		exit 1
	fi
fi

if [ -f /root/HARDCORE ] && [ "${website_url}" = "none" ]
then
	"${RM}" -f /root/HARDCORE
fi

exit 0
