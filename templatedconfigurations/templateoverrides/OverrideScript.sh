#!/bin/sh
#: Name:        OverrideScript.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (OverrideScript.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       OverrideScript.sh [options]
#:              OverrideScript.sh [-h|--help]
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
if [ -r /home/buildhome.dat ]
then
	BUILD_HOME="$(cat /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi

fi

run_service_command_script="${BUILD_HOME}/helpers/services/RunServiceCommand.sh"
initialise_editor_script="${BUILD_HOME}/initialisation/InitialiseEditor.sh"
install_firewall_script="${BUILD_HOME}/installation/InstallFirewall.sh"
initialise_firewall_script="${BUILD_HOME}/services/security/firewall/InitialiseFirewall.sh"

export BUILDMACHINE_USER="agile-user"
export BUILDMACHINE_PASSWORD="Hjdhfb34hd£" #Make sure any password you choose is strong enough to pass any strength enforcement rules of your OS (vultr is really strict and a weak password will be a problem) also, do not use the dollar symbol in your password
export BUILDMACHINE_SSH_PORT="1035"
export LAPTOP_IP=""
git_branch="main"
config_git_branch="main"

"${ECHO}" '
#BASE OVERRIDES
export SSH="" #paste your public key here
export SELECTED_TEMPLATE="" #set if using hardcore build
' > /root/Environment.env

#XXXECHOZZZ
#XXXYYYZZZ
#XXXROOTENVZZZ

. /root/Environment.env

#XXXSTACKYYY

#set -x

"${ECHO}" "${BUILDMACHINE_USER}" > /root/buildmachine_user.dat

OUT_FILE="buildmachine-out-$(${DATE} | ${SED} 's/ //g')"
exec 1>>/root/${OUT_FILE}
ERR_FILE="buildmachine-err-$(${DATE} | ${SED} 's/ //g')"
exec 2>>/root/${ERR_FILE}

"${ADDUSER}" --disabled-password --gecos "" ${BUILDMACHINE_USER}
"${SED}" -i '$ a\ ClientAliveInterval 60\nTCPKeepAlive yes\nClientAliveCountMax 10000' /etc/ssh/sshd_config
"${ECHO}" ${BUILDMACHINE_USER}:${BUILDMACHINE_PASSWORD} | "${SUDO}" -S "${CHPASSWD}"
"${GPASSWD}" -a ${BUILDMACHINE_USER} sudo

"${MKDIR}" -p /home/${BUILDMACHINE_USER}/.ssh
"${ECHO}" "${SSH}" >> /home/${BUILDMACHINE_USER}/.ssh/authorized_keys

"${ECHO}" "PasswordAuthentication no
PermitRootLogin no
KbdInteractiveAuthentication no
AddressFamily inet
LoginGraceTime 60
StrictModes yes
MaxAuthTries 3
MaxSessions 10
PubkeyAuthentication yes
PermitEmptyPasswords no
KerberosAuthentication no
GSSAPIAuthentication no
UsePAM yes
X11Forwarding no" >> /etc/ssh/sshd_config.d/99-hardening.conf

if [ "${BUILDMACHINE_SSH_PORT}" = "" ]
then
	BUILDMACHINE_SSH_PORT="22"
fi

"${ECHO}" "Port ${BUILDMACHINE_SSH_PORT}" >> /etc/ssh/sshd_config.d/99-hardening.conf
"${ECHO}" "AllowUsers ${BUILDMACHINE_USER}@${LAPTOP_IP}" >> /etc/ssh/sshd_config.d/99-hardening.conf

"${APT_GET}" -qq -y update
"${APT_GET}" -qq -y install git

cd /home/${BUILDMACHINE_USER}

if [ "${INFRASTRUCTURE_REPOSITORY_OWNER}" != "" ]
then
	"${GIT}" clone  -b ${git_branch} --single-branch https://${INFRASTRUCTURE_REPOSITORY_PROVIDER_URL}/${INFRASTRUCTURE_REPOSITORY_OWNER}/adt-build-machine-scripts.git
else
	"${GIT}" clone  -b ${git_branch} --single-branch https://github.com/wintersys-dev/adt-build-machine-scripts.git
fi

if [ "${CONFIGURATION_REPOSITORY_OWNER}" != "" ]
then
	"${GIT}" clone  -b ${config_git_branch} --single-branch https://${CONFIGURATION_REPOSITORY_PROVIDER_URL}/${CONFIGURATION_REPOSITORY_OWNER}/adt-configuration-settings.git
else
	"${GIT}" clone  -b ${config_git_branch} --single-branch https://github.com/wintersys-dev/adt-configuration-settings.git
fi

BUILD_HOME="/home/${BUILDMACHINE_USER}/adt-build-machine-scripts"
"${ECHO}" ${BUILD_HOME} > /home/buildhome.dat

"${SED}" -i "s/^GITBRANCH:.*/GITBRANCH:${git_branch}/g" ${BUILD_HOME}/configuration/software.dat

"${FIND}" /home/${BUILDMACHINE_USER} -type d -exec chmod 755 {} \;
"${FIND}" /home/${BUILDMACHINE_USER} -type f -exec chmod 744 {} \;

/bin/sh "${run_service_command_script}" ssh restart

if [ ! -d ${BUILD_HOME}/runtime ]
then
	"${MKDIR}" -p ${BUILD_HOME}/runtime
fi
"${TOUCH}" ${BUILD_HOME}/runtime/LAPTOPIP:${LAPTOP_IP}
"${TOUCH}" ${BUILD_HOME}/runtime/BUILDMACHINEPORT:${BUILDMACHINE_SSH_PORT}

if [ "${BUILD_IDENTIFIER}" != "" ]
then
	"${ECHO}" ${BUILD_IDENTIFIER} > ${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER
fi

if ( [ "${CLOUDHOST}" != "" ] )
then
        /bin/echo ${CLOUDHOST} > ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST
fi

/usr/bin/env | /usr/bin/tr ' \t' '_' > /root/build_environment

#Set up anything that we would like to set for the code editors we are using
"${initialise_editor_script}"

/bin/sh "${install_firewall_script}" "$(${CAT} /etc/issue | ${TR} '[:upper:]' '[:lower:]' | "${EGREP}" -o '(ubuntu|debian)')"
"${initialise_firewall_script}"
