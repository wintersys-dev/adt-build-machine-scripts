#!/bin/sh
#: Name:        ObtainSSLCertificate.sh
#: Purpose:     Issues an SSL/TLS certificate via acme.sh DNS-01 challenge with CA failover on the build machine.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ObtainSSLCertificate.sh [website_url] [auth: yes|no] [dest_cert] [dest_key]
#:              ObtainSSLCertificate.sh [-h|--help]
#:              Parameters:
#:              $1         [Optional] Target domain name (defaults to WEBSITE_URL from build configuration)
#:              $2         [Optional] Set to "yes" to issue using AUTH_SERVER_URL and AUTH_DNS_* credentials
#:              $3         [Optional] Destination path to copy fullchain certificate (cleans staged cert if set)
#:              $4         [Optional] Destination path to copy private key (cleans staged key if set)
#:              Environment:
#:              BUILD_HOME Resolved automatically from /home/buildhome.dat and exported
#:              Dependencies:
#:              - /home/buildhome.dat
#:              - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:              - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:              - ${BUILD_HOME}/installation/InstallSocat.sh
#:              - ${BUILD_HOME}/installation/InstallAcme.sh
#:              - ${BUILD_HOME}/services/security/ssl/acme/<DNS_CHOICE>/ApplyOverrideAndIssue.sh
#:              - ${HOME}/.acme.sh/acme.sh
#:              - External binaries: cat, echo, grep, cut, date, mv, cp, rm
#:              Exit Codes:
#:              0          SSL/TLS certificate issued cleanly by primary or backup ACME CA
#:              1          Missing /home/buildhome.dat, missing required variables/helpers, or issuance failure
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

# Resolve the build machine toolkit root directory from /home/buildhome.dat
if [ -r /home/buildhome.dat ]
then
	BUILD_HOME="$(cat /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi

	export BUILD_HOME
else
	"${ECHO}" "Application build configuration file missing at /home/buildhome.dat" >&2
	exit 1
fi

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
install_socat_script="${BUILD_HOME}/installation/InstallSocat.sh"
install_acme_script="${BUILD_HOME}/installation/InstallAcme.sh"

if [ -z "${BUILD_HOME}" ] || [ ! -d "${BUILD_HOME}" ]
then
	"${ECHO}" "Error: Resolved BUILD_HOME directory '${BUILD_HOME}' is invalid." >&2
	exit 1
fi

status()
{
	"${log_status_messages_script}" "${1}"
}

if [ ! -x "${get_variable_value_script}" ]
then
	status "Error: GetVariableValue.sh missing or not executable at ${get_variable_value_script}"
	exit 1
fi

website_url="${1}"
auth="${2}"
dest_cert="${3}"
dest_key="${4}"

set +e
SYSTEM_FROM_EMAIL_ADDRESS="$("${get_variable_value_script}" 'SYSTEM_FROM_EMAIL_ADDRESS')"
DNS_USERNAME="$("${get_variable_value_script}" 'DNS_USERNAME')"
DNS_SECURITY_KEY="$("${get_variable_value_script}" 'DNS_SECURITY_KEY')"
DNS_CHOICE="$("${get_variable_value_script}" 'DNS_CHOICE')"
BUILDOS="$("${get_variable_value_script}" 'BUILDOS')"
SSL_GENERATION_SERVICE="$("${get_variable_value_script}" 'SSL_GENERATION_SERVICE')"
SSL_LIVE_CERT="$("${get_variable_value_script}" 'SSL_LIVE_CERT')"

if [ -n "${website_url}" ]
then
	WEBSITE_URL="${website_url}"
else
	WEBSITE_URL="$("${get_variable_value_script}" 'WEBSITE_URL')"
fi

if [ "${auth}" = "yes" ]
then
	WEBSITE_URL="$("${get_variable_value_script}" 'AUTH_SERVER_URL')"
	DNS_USERNAME="$("${get_variable_value_script}" 'AUTH_DNS_USERNAME')"
	DNS_SECURITY_KEY="$("${get_variable_value_script}" 'AUTH_DNS_SECURITY_KEY')"
	DNS_CHOICE="$("${get_variable_value_script}" 'AUTH_DNS_CHOICE')"
fi
set -e

if [ -z "${WEBSITE_URL}" ] || [ -z "${DNS_CHOICE}" ] || [ -z "${BUILDOS}" ]
then
	status "Error: Missing required SSL/DNS configuration values (WEBSITE_URL, DNS_CHOICE, or BUILDOS)."
	exit 1
fi

apply_override_and_issue_script="${BUILD_HOME}/services/security/ssl/acme/${DNS_CHOICE}/ApplyOverrideAndIssue.sh"

server="letsencrypt"
backup_server="zerossl"
if [ "${SSL_GENERATION_SERVICE}" = "ZEROSSL" ]
then
	server="zerossl"
	backup_server="letsencrypt"
fi

if [ -z "${SYSTEM_FROM_EMAIL_ADDRESS}" ]
then
	SYSTEM_FROM_EMAIL_ADDRESS="${DNS_USERNAME}"
fi

if [ -z "${SYSTEM_FROM_EMAIL_ADDRESS}" ]
then
	status "Error: Neither SYSTEM_FROM_EMAIL_ADDRESS nor DNS_USERNAME is set for ACME account registration."
	exit 1
fi

acme_home="${HOME}/.acme.sh"
acme_script="${acme_home}/acme.sh"
acme_bin="${acme_script}"
acme_domain_dir="${acme_home}/${WEBSITE_URL}_ecc"
acme_cert="${acme_domain_dir}/fullchain.cer"
acme_key="${acme_domain_dir}/${WEBSITE_URL}.key"


"${install_socat_script}" "${BUILDOS}"
"${install_acme_script}" "${BUILDOS}" "${SYSTEM_FROM_EMAIL_ADDRESS}"

if [ ! -x "${acme_bin}" ]
then
	status "Error: acme.sh binary not found or not executable at ${acme_bin}"
	exit 1
fi

if "${acme_bin}" --update-account -m "${SYSTEM_FROM_EMAIL_ADDRESS}" --server "${server}" --home "${acme_home}"
then
	status "Successfully updated ACME account."
else
	status "Failed to update an existing ACME account registering a new account."
	"${acme_bin}" --register-account -m "${SYSTEM_FROM_EMAIL_ADDRESS}" --server zerossl --home "${acme_home}"
fi

"${acme_bin}" --set-default-ca --server "${server}"

staging_flag=""
if [ "${SSL_LIVE_CERT}" = "0" ]
then
	staging_flag="--staging"
fi

cleanup_cf_env()
{
	unset CF_Account_ID CF_Token CF_Key CF_Email
}
trap cleanup_cf_env EXIT INT TERM

issue_with_failover()
{
	dns_plugin="${1}"

	set +e
	"${acme_bin}" --issue --dns "${dns_plugin}" -d "${WEBSITE_URL}" --server "${server}" ${staging_flag} --standalone --force --always-force-new-domain-key
	issue_exit="$?"
	set -e

	if [ "${issue_exit}" -ne 0 ]
	then
		status "Warning: Primary CA (${server}) failed for ${WEBSITE_URL}; retrying with backup CA (${backup_server})..."
		"${acme_bin}" --issue --dns "${dns_plugin}" -d "${WEBSITE_URL}" --server "${backup_server}" ${staging_flag} --standalone --force --always-force-new-domain-key
	fi
}

issue_script="${apply_override_and_issue_script}"

if [ ! -f "${apply_override_and_issue_script}" ]
then
	status "Error: DNS credentials script not found at ${apply_override_and_issue_script}"
	exit 1
fi

if [ ! -x "${apply_override_and_issue_script}" ]
then
	status "Error: DNS credentials script at ${apply_override_and_issue_script} is not executable."
	exit 1
fi

count=1
issued="no"

while [ "${count}" -le 5 ]
do
	status "Attempting to generate SSL Certificate via acme.sh, this is attempt ${count} of 5"

	if [ -d "${BUILD_HOME}/.lego" ]
	then
		timestamp="$(${DATE} +%Y%m%d%H%M%S)"
		"${MV}" "${BUILD_HOME}/.lego" "${BUILD_HOME}/.lego-previous-${timestamp}"
	fi

	if [ -d "${acme_domain_dir}" ]
	then
		"${RM}" -rf "${acme_domain_dir}"
	fi

	set +e
	. "${apply_override_and_issue_script}"
	exit_code="$?"
	set -e

	if [ "${exit_code}" -eq 0 ] && [ -f "${acme_cert}" ] && [ -f "${acme_key}" ]
	then
		if [ -n "${dest_cert}" ] && [ -n "${dest_key}" ]
		then
			"${CP}" "${acme_cert}" "${dest_cert}"
			"${CP}" "${acme_key}" "${dest_key}"
			"${RM}" -f "${acme_cert}" "${acme_key}"
		fi
		issued="yes"
		break
	fi

	count=$((count + 1))
done

cleanup_cf_env
trap - EXIT INT TERM

if [ "${issued}" != "yes" ]
then
	[ -n "${dest_cert}" ] && "${RM}" -f "${acme_cert}" "${acme_key}"
	status "Error: Failed to issue SSL certificate for ${WEBSITE_URL} after 5 attempts."
	exit 1
fi

exit 0
