#!/bin/sh
#: Name:        InitialiseCloudhostConfig.sh
#: Purpose:     Initialises and validates CLI configuration files for the active cloudhost provider (doctl, exo, linode-cli, or vultr-cli).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseCloudhostConfig.sh [-h|--help]
#:              Parameters:
#:              None
#:              Environment:
#:              BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:              Dependencies:
#:              - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:              - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:              - ${BUILD_HOME}/initialisation/<cloudhost>/configfiles/*.tmpl
#:              - ${BUILD_HOME}/configuration/software.dat
#:              - Provider CLIs: doctl, exo, linode-cli, vultr
#:              - External binaries: echo, grep, cut, cat, pwd, mkdir, cp, sed, chown, chmod, touch, awk, sleep
#:              Exit Codes:
#:              0          Cloudhost CLI configuration initialised and verified cleanly
#:              1          Layout faults, missing credentials/templates, or CLI verification failure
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
set -x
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

abort_build () {
	status "${1}"
	"${TOUCH}" /tmp/END_IT_ALL
	exit 1
}

# Extract cloudhost provider and authentication variables
cloudhost="$("${get_variable_value_script}" CLOUDHOST)"
token="$("${get_variable_value_script}" TOKEN)"
cloudhost_account_id="$("${get_variable_value_script}" CLOUDHOST_ACCOUNT_ID)"
build_identifier="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
region="$("${get_variable_value_script}" REGION)"
access_key="$("${get_variable_value_script}" ACCESS_KEY)"
secret_key="$("${get_variable_value_script}" SECRET_KEY)"
dns_security_key="$("${get_variable_value_script}" DNS_SECURITY_KEY)"

runtime_dir="${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}"
if [ ! -d "${runtime_dir}" ]
then
	"${MKDIR}" -p "${runtime_dir}"
fi

# Configure DigitalOcean CLI (doctl)
if [ "${cloudhost}" = "digitalocean" ]
then
	status "Configuring Digital Ocean CLI tool"

	if [ -z "${token}" ]
	then
		abort_build "Couldn't find your digital ocean account personal access token in your template, will have to exit"
	fi

	tmpl_file="${BUILD_HOME}/initialisation/digitalocean/configfiles/digitalocean.tmpl"
	if [ ! -f "${tmpl_file}" ]
	then
		abort_build "Digital Ocean CLI template missing at ${tmpl_file}"
	fi

	"${MKDIR}" -p "${BUILD_HOME}/.config/doctl" /root/.config/doctl
	"${CP}" "${tmpl_file}" "${BUILD_HOME}/.config/doctl/config.yaml"
	"${SED}" -i "s|XXXXTOKENXXXX|${token}|g" "${BUILD_HOME}/.config/doctl/config.yaml"

	"${ECHO}" "${token}" > "${runtime_dir}/TOKEN"
	"${CHMOD}" 700 "${runtime_dir}/TOKEN"

	"${CP}" "${BUILD_HOME}/.config/doctl/config.yaml" /root/.config/doctl/config.yaml
	"${CHOWN}" root:root "${BUILD_HOME}/.config/doctl/config.yaml" /root/.config/doctl/config.yaml
	"${CHMOD}" 400 "${BUILD_HOME}/.config/doctl/config.yaml" /root/.config/doctl/config.yaml

	"${CP}" "${BUILD_HOME}/.config/doctl/config.yaml" "${BUILD_HOME}/.config/doctl/dns-do-config.yaml"
	"${CP}" "${BUILD_HOME}/.config/doctl/config.yaml" /root/.config/doctl/dns-do-config.yaml
	"${CHOWN}" root:root "${BUILD_HOME}/.config/doctl/dns-do-config.yaml" /root/.config/doctl/dns-do-config.yaml
	"${CHMOD}" 400 "${BUILD_HOME}/.config/doctl/dns-do-config.yaml" /root/.config/doctl/dns-do-config.yaml

	"${SED}" -i "s|^access-token.*|access-token: ${dns_security_key}|" "${BUILD_HOME}/.config/doctl/dns-do-config.yaml"
	"${SED}" -i "s|^access-token.*|access-token: ${dns_security_key}|" /root/.config/doctl/dns-do-config.yaml

	set +e
	/usr/local/bin/doctl balance get
	cli_status="$?"
	set -e

	if [ "${cli_status}" -ne 0 ]
	then
		abort_build "Couldn't get the Digitalocean CLI tool to work. Is your personal access token valid in your template?"
	fi
fi

# Configure Exoscale CLI (exo)
if [ "${cloudhost}" = "exoscale" ]
then
	status "Configuring Exoscale CLI tool"

	if [ -z "${cloudhost_account_id}" ]
	then
		abort_build "Couldn't find your exoscale cloud email address in your template, will have to exit"
	fi

	if [ -z "${region}" ]
	then
		abort_build "Couldn't find your region in your template, will have to exit"
	fi

	if [ -z "${access_key}" ]
	then
		abort_build "Couldn't find your access key in your template, will have to exit"
	fi

	if [ -z "${secret_key}" ]
	then
		abort_build "Couldn't find your secret key in your template, will have to exit"
	fi

	tmpl_file="${BUILD_HOME}/initialisation/exoscale/configfiles/exoscale.tmpl"
	if [ ! -f "${tmpl_file}" ]
	then
		abort_build "Exoscale CLI template missing at ${tmpl_file}"
	fi

	"${CP}" "${tmpl_file}" "${BUILD_HOME}/.exoscale.toml"
	"${SED}" -i "s|XXXXCLOUDEMAILADDRESSXXXX|${cloudhost_account_id}|g" "${BUILD_HOME}/.exoscale.toml"
	"${SED}" -i "s|XXXXREGIONXXXX|${region}|g" "${BUILD_HOME}/.exoscale.toml"
	"${SED}" -i "s|XXXXACCESSKEYXXXX|${access_key}|g" "${BUILD_HOME}/.exoscale.toml"
	"${SED}" -i "s|XXXXSECRETKEYXXXX|${secret_key}|g" "${BUILD_HOME}/.exoscale.toml"

	"${MKDIR}" -p /root/.config/exoscale
	"${CP}" "${BUILD_HOME}/.exoscale.toml" /root/.config/exoscale/exoscale.toml
	"${CHOWN}" root:root "${BUILD_HOME}/.exoscale.toml" /root/.config/exoscale/exoscale.toml
	"${CHMOD}" 400 "${BUILD_HOME}/.exoscale.toml" /root/.config/exoscale/exoscale.toml

	"${CP}" "${BUILD_HOME}/.exoscale.toml" "${BUILD_HOME}/.dns-exoscale.toml"
	"${CP}" /root/.config/exoscale/exoscale.toml /root/.config/exoscale/dns-exoscale.toml

	dns_access_key="$(${ECHO} "${dns_security_key}" | ${AWK} -F':' '{print $1}')"
	dns_secret_key="$(${ECHO} "${dns_security_key}" | ${AWK} -F':' '{print $2}')"

	"${SED}" -i "s|key.*|key = \"${dns_access_key}\"|" "${BUILD_HOME}/.dns-exoscale.toml"
	"${SED}" -i "s|secret.*|secret = \"${dns_secret_key}\"|" "${BUILD_HOME}/.dns-exoscale.toml"
	"${SED}" -i "s|key.*|key = \"${dns_access_key}\"|" /root/.config/exoscale/dns-exoscale.toml
	"${SED}" -i "s|secret.*|secret = \"${dns_secret_key}\"|" /root/.config/exoscale/dns-exoscale.toml

	set +e
	"${EXO}" status
	cli_status="$?"
	set -e

	if [ "${cli_status}" -ne 0 ]
	then
		abort_build "Couldn't get the Exoscale CLI tool to work. Are your API access keys valid in your template?"
	fi
fi

# Configure Linode CLI (linode-cli)
orchestration_tool="$(${AWK} -F':' '/^ORCHESTRATION_TOOL:/ {print $NF}' "${BUILD_HOME}/configuration/software.dat")"
if [ "${cloudhost}" = "linode-DISABLED" ] && [ "${orchestration_tool}" = "cli" ]
then
	status "Configuring Linode CLI tool"

	if [ -z "${cloudhost_account_id}" ]
	then
		abort_build "Couldn't find your linode account username in your template, will have to exit"
	fi

	if [ -z "${token}" ]
	then
		abort_build "Couldn't find your linode account personal access token in your template, will have to exit"
	fi

	if [ -z "${region}" ]
	then
		abort_build "Couldn't find your region id in your template, will have to exit"
	fi

	tmpl_file="${BUILD_HOME}/initialisation/linode/configfiles/linode-cli.tmpl"
	if [ ! -f "${tmpl_file}" ]
	then
		abort_build "Linode CLI template missing at ${tmpl_file}"
	fi

	"${CP}" "${tmpl_file}" "${BUILD_HOME}/.linode-cli"
	"${SED}" -i "s|XXXXLINODEACCOUNTUSERNAMEXXXX|${cloudhost_account_id}|g" "${BUILD_HOME}/.linode-cli"
	"${SED}" -i "s|XXXXTOKENXXXX|${token}|g" "${BUILD_HOME}/.linode-cli"
	"${SED}" -i "s|XXXXREGIONXXXX|${region}|g" "${BUILD_HOME}/.linode-cli"

	"${MKDIR}" -p /root/.config
	"${ECHO}" "${token}" > "${runtime_dir}/TOKEN"
	"${CHMOD}" 700 "${runtime_dir}/TOKEN"

	"${CP}" "${BUILD_HOME}/.linode-cli" /root/.config/linode-cli
	"${CHOWN}" root:root /root/.config/linode-cli "${BUILD_HOME}/.linode-cli"
	"${CHMOD}" 400 /root/.config/linode-cli "${BUILD_HOME}/.linode-cli"

	"${CP}" "${BUILD_HOME}/.linode-cli" "${BUILD_HOME}/.dns-linode-cli"
	"${CP}" /root/.config/linode-cli /root/.config/dns-linode-cli

	"${SED}" -i "s|^token.*|token = ${dns_security_key}|" "${BUILD_HOME}/.dns-linode-cli"
	"${SED}" -i "s|^token.*|token = ${dns_security_key}|" /root/.config/dns-linode-cli

	if "${GREP}" -q '^CLOUDCLITOOL:linode-cli:snap' "${BUILD_HOME}/configuration/software.dat"
	then
		/snap/bin/linode-cli >/dev/null 2>&1 &
		count="0"
		while { [ ! -f /root/snap/linode-cli/current/.config/linode-cli ] || [ ! -f /root/snap/linode-cli/current/.config/dns-linode-cli ]; } && [ "${count}" -lt 5 ]
		do
			"${CP}" /root/.config/linode-cli /root/snap/linode-cli/current/.config/linode-cli >/dev/null 2>&1 || true
			"${CP}" /root/.config/dns-linode-cli /root/snap/linode-cli/current/.config/dns-linode-cli >/dev/null 2>&1 || true
			count="$((count + 1))"
			"${SLEEP}" 5
		done
	fi

	set +e
	/usr/local/bin/linode-cli account view
	cli_status="$?"
	set -e

	if [ "${cli_status}" -ne 0 ]
	then
		abort_build "Couldn't get the Linode CLI tool to work. Is your personal access token valid in your template?"
	fi

	/usr/local/bin/linode-cli region-table >/dev/null

	"${SED}" -i "s|${token}|\$TOKEN|g" "${BUILD_HOME}/.linode-cli"
	"${SED}" -i "s|${token}|\$TOKEN|g" /root/.config/linode-cli
	"${SED}" -i "s|${token}|\$TOKEN|g" "${BUILD_HOME}/.dns-linode-cli"
	"${SED}" -i "s|${token}|\$TOKEN|g" /root/.config/dns-linode-cli
fi

# Configure Vultr CLI (vultr-cli)
if [ "${cloudhost}" = "vultr" ]
then
	status "Configuring Vultr CLI tool"

	if [ -z "${token}" ]
	then
		abort_build "Couldn't find your vultr API key from your template - will have to exit...."
	fi

	"${ECHO}" "${token}" > "${runtime_dir}/TOKEN"
	"${ECHO}" "api-key: ${token}" > "${BUILD_HOME}/.vultr-cli.yaml"
	"${ECHO}" "api-key: ${token}" > /root/.vultr-cli.yaml
	"${CHOWN}" root:root "${runtime_dir}/TOKEN" "${BUILD_HOME}/.vultr-cli.yaml" /root/.vultr-cli.yaml
	"${CHMOD}" 400 "${runtime_dir}/TOKEN" "${BUILD_HOME}/.vultr-cli.yaml" /root/.vultr-cli.yaml

	"${ECHO}" "${dns_security_key}" > "${runtime_dir}/DNS_TOKEN"
	"${ECHO}" "api-key: ${dns_security_key}" > "${BUILD_HOME}/.dns-vultr-cli.yaml"
	"${ECHO}" "api-key: ${dns_security_key}" > /root/.dns-vultr-cli.yaml
	"${CHOWN}" root:root "${runtime_dir}/DNS_TOKEN" "${BUILD_HOME}/.dns-vultr-cli.yaml" /root/.dns-vultr-cli.yaml
	"${CHMOD}" 400 "${runtime_dir}/DNS_TOKEN" "${BUILD_HOME}/.dns-vultr-cli.yaml" /root/.dns-vultr-cli.yaml

	set +e
	"${VULTR}" account info
	cli_status="$?"
	set -e

	if [ "${cli_status}" -ne 0 ]
	then
		abort_build "Couldn't get the Vultr CLI tool to work. Is your personal access token valid in your template?"
	fi
fi

"${ECHO}" "${cloudhost}" > "${BUILD_HOME}/runtime/BUILD_MACHINE_CLOUDHOST"

exit 0
