#!/bin/sh
#: Name:        ObtainSSLCertificate.sh
#: Purpose:     Issues an SSL/TLS certificate via the lego ACME client using DNS-01 challenges on the build machine.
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
#:              - ${BUILD_HOME}/installation/InstallLego.sh
#:              - ${BUILD_HOME}/services/security/ssl/lego/<DNS_CHOICE>/LoadCredentials.sh
#:              - /usr/bin/lego
#:              - External binaries: cat, echo, grep, cut, date, mkdir, mv, cp, rm, find, readlink, touch
#:              Exit Codes:
#:              0          SSL/TLS certificate issued cleanly by lego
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
install_lego_script="${BUILD_HOME}/installation/InstallLego.sh"

if [ -z "${BUILD_HOME}" ] || [ ! -d "${BUILD_HOME}" ]
then
	"${ECHO}" "Error: Resolved BUILD_HOME directory '${BUILD_HOME}' is invalid." >&2
	exit 1
fi

status()
{
	"${log_status_messages_script}" "${1}"
}

website_url="${1}"
auth="${2}"
dest_cert="${3}"
dest_key="${4}"

var_helper="${get_variable_value_script}"

if [ ! -x "${get_variable_value_script}" ]
then
	status "Error: GetVariableValue.sh missing or not executable at ${get_variable_value_script}"
	exit 1
fi

set +e
BUILDOS="$("${get_variable_value_script}" 'BUILDOS')"
DNS_CHOICE="$("${get_variable_value_script}" 'DNS_CHOICE')"
SSL_LIVE_CERT="$("${get_variable_value_script}" 'SSL_LIVE_CERT')"
DNS_USERNAME="$("${get_variable_value_script}" 'DNS_USERNAME')"
DNS_SECURITY_KEY="$("${get_variable_value_script}" 'DNS_SECURITY_KEY')"
SSL_GENERATION_METHOD="$("${get_variable_value_script}" 'SSL_GENERATION_METHOD')"
SSL_GENERATION_SERVICE="$("${get_variable_value_script}" 'SSL_GENERATION_SERVICE')"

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
	"${ECHO}" "Error: Missing required SSL/DNS context variables (WEBSITE_URL, DNS_CHOICE, or BUILDOS)." >&2
	exit 1
fi

export GOROOT=/usr/local/go
export GOPATH="${HOME}"
export PATH="${GOPATH}/bin:${GOROOT}/bin:${PATH}"

if [ ! -x /usr/bin/lego ]
then
	"${install_lego_script}" "${BUILDOS}"
fi

if [ ! -x /usr/bin/lego ]
then
	"${ECHO}" "Error: ${LEGO} not found or not executable after installation." >&2
	exit 1
fi

lego_dir="${BUILD_HOME}/.lego"

# Rotate any previous lego working directory before starting fresh
if [ -d "${lego_dir}" ]
then
	timestamp="$(${DATE} +%Y%m%d%H%M%S)"
	"${MV}" "${lego_dir}" "${BUILD_HOME}/.lego-previous-${timestamp}"
fi

"${MKDIR}" -p "${lego_dir}/accounts" "${lego_dir}/certificates"

url_server=""

if [ "${SSL_GENERATION_METHOD}" = "AUTOMATIC" ] && [ "${SSL_GENERATION_SERVICE}" = "LETSENCRYPT" ]
then
	if [ "${SSL_LIVE_CERT}" = "0" ]
	then
		url_server="--server=https://acme-staging-v02.api.letsencrypt.org/directory"
	else
		url_server="--server=https://acme-v02.api.letsencrypt.org/directory"
	fi
elif [ "${SSL_GENERATION_METHOD}" = "AUTOMATIC" ] && [ "${SSL_GENERATION_SERVICE}" = "ZEROSSL" ]
then
	url_server="--server=https://acme.zerossl.com/v2/DV90"
fi

cleanup_dns_env()
{
	unset CLOUDFLARE_DNS_API_TOKEN CF_API_EMAIL CF_API_KEY \
	DO_AUTH_TOKEN DO_POLLING_INTERVAL DO_PROPAGATION_TIMEOUT \
	EXOSCALE_API_KEY EXOSCALE_API_SECRET EXOSCALE_POLLING_INTERVAL EXOSCALE_PROPAGATION_TIMEOUT \
	LINODE_TOKEN LINODE_POLLING_INTERVAL LINODE_PROPAGATION_TIMEOUT LINODE_HTTP_TIMEOUT \
	VULTR_API_KEY VULTR_POLLING_INTERVAL VULTR_PROPAGATION_TIMEOUT LEGO_DISABLE_CNAME_SUPPORT
}
trap cleanup_dns_env EXIT INT TERM

status "Generating new SSL certificate for the ${DNS_CHOICE} DNS service"

load_credentials_script="${BUILD_HOME}/services/security/ssl/lego/${DNS_CHOICE}/LoadCredentials.sh"
credentials_script="${load_credentials_script}"

if [ ! -f "${credentials_script}" ]
then
	status "Error: DNS credentials script not found at ${credentials_script}"
	exit 1
fi

if [ ! -x "${credentials_script}" ]
then
	status "Error: DNS credentials script at ${credentials_script} is not executable."
	exit 1
fi

set +e
. "${credentials_script}"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ]
then
	status "Error: ${credentials_script} exited with error code ${exit_code}."
	exit 1
fi

issuer_cert="${lego_dir}/certificates/${WEBSITE_URL}.issuer.crt"
lego_cert="${lego_dir}/certificates/${WEBSITE_URL}.crt"
lego_key="${lego_dir}/certificates/${WEBSITE_URL}.key"
issued="no"

if [ ! -f "${issuer_cert}" ] || [ -z "$(${FIND} "${issuer_cert}" -mmin -5 2>/dev/null)" ]
then
	status "Please wait, valid certificate not found, trying to issue SSL certificate for your domain ${WEBSITE_URL}"

	count=1
	while [ "${count}" -le 5 ]
	do
		status "Attempting to generate SSL Certificate, this is attempt ${count} of 5"

		set +e
		"${LEGO}" run --path "${lego_dir}" \
		--email "${DNS_USERNAME}" \
		--domains "${WEBSITE_URL}" \
		--dns "${DNS_CHOICE}" \
		${url_server} \
		--cert.timeout 120 \
		--dns.resolvers 1.1.1.1:53 \
		--dns.resolvers 8.8.8.8:53 \
		--accept-tos

		lego_exit="$?"
		set -e

		if [ -L /usr/bin/lego ] && [ "$(${READLINK} -f ${LEGO})" = "/snap/bin/lego" ]
		then
			snap_cert_dir="/var/snap/lego/common/.lego/certificates"
			if [ -f "${snap_cert_dir}/${WEBSITE_URL}.issuer.crt" ]
			then
				"${CP}" "${snap_cert_dir}/${WEBSITE_URL}.issuer.crt" "${issuer_cert}"
				"${CP}" "${snap_cert_dir}/${WEBSITE_URL}.crt" "${lego_cert}"
				"${CP}" "${snap_cert_dir}/${WEBSITE_URL}.key" "${lego_key}"
			fi
		fi

		if [ "${lego_exit}" -eq 0 ] && [ -n "$(${FIND} "${issuer_cert}" -mmin -5 2>/dev/null)" ]
		then
			issued="yes"
			break
		fi

		count=$((count + 1))
	done
else
	issued="yes"
fi

cleanup_dns_env
trap - EXIT INT TERM

if [ "${issued}" = "yes" ] && [ -f "${lego_cert}" ] && [ -f "${lego_key}" ]
then
	if [ -n "${dest_cert}" ] && [ -n "${dest_key}" ]
	then
		"${CP}" "${lego_cert}" "${dest_cert}"
		"${CP}" "${lego_key}" "${dest_key}"
		"${RM}" -f "${lego_cert}" "${lego_key}"
	fi
	exit 0
fi

[ -n "${dest_cert}" ] && "${RM}" -f "${lego_cert}" "${lego_key}"
status "FAILED TO ISSUE SSL CERTIFICATE (what is SSL_LIVE_CERT set to and have you hit an issuance limit for ${WEBSITE_URL}?)"
status "Will have to exit, can't continue without the SSL certificate being set up"
"${TOUCH}" /tmp/END_IT_ALL
exit 1
