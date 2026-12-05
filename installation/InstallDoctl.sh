#!/bin/sh
#: Name:        InstallDoctl.sh
#: Purpose:     This script will install the doctl cli toolkit
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallDoctl.sh [options]
#:              InstallDoctl.sh [-h|--help]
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


if [ "${1}" != "" ]
then
	buildos="${1}"
fi

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

manager=""
options=""
tail_options=""
if [ "$(${GREP} "^PACKAGEMANAGER:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $NF}')" = "apt" ]
then
	manager="${APT}"
	options="-o DPkg::Lock::Timeout=-1 -o Dpkg::Use-Pty=0 -qq -y"
elif [ "$(${GREP} "^PACKAGEMANAGER:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $NF}')" = "apt-get" ]
then
	manager="${APT_GET}"
	options="-o DPkg::Lock::Timeout=-1 -o Dpkg::Use-Pty=0 -qq -y"
elif [ "$(${GREP} "^PACKAGEMANAGER:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $NF}')" = "nala" ]
then
	manager="${NALA}"
	tail_options="-y"
elif [ "$(${GREP} "^PACKAGEMANAGER:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $NF}')" = "aptitude" ]
then
	manager="${APTITUDE}"
	options="-y -o Dpkg::Options::='--force-confdef' -o Dpkg::Options::='--force-confold'"
fi

export DEBIAN_FRONTEND=noninteractive
install_command="${manager} ${options} install "

if [ ! -f /usr/local/bin/doctl ]
then
	if [ "${buildos}" = "ubuntu" ]
	then
		if [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:doctl:snap)" != "" ]
		then
			eval ${install_command} snapd ${tail_options}
			snap="$(${WHEREIS} snap | ${AWK} -F':' '{print $NF}' | "${AWK}" '{print $1}')"
			${snap} install doctl
			"${LN}" -s /snap/bin/doctl /usr/local/bin/doctl
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:doctl:binary)" != "" ]
		then
			"${CURL}" -sL $("${CURL}" -s https://api.github.com/repos/digitalocean/doctl/releases/latest | "${GREP}" "http.*linux-amd64.tar.gz" | "${AWK}" '{print $2}' | "${SED}" 's|[\"\,]*||g') | "${TAR}" xzvf - -C /usr/local/bin
		fi
	fi

	if [ "${buildos}" = "debian" ]
	then
		if [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:doctl:snap)" != "" ]
		then
			eval ${install_command} snapd ${tail_options}
			snap="$(${WHEREIS} snap | ${AWK} -F':' '{print $NF}' | "${AWK}" '{print $1}')"
			${snap} install doctl
			"${LN}" -s /snap/bin/doctl /usr/local/bin/doctl
		elif [ "$(${GREP} "^CLOUDCLITOOL:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} CLOUDCLITOOL:doctl:binary)" != "" ]
		then
			"${CURL}" -sL $("${CURL}" -s https://api.github.com/repos/digitalocean/doctl/releases/latest | "${GREP}" "http.*linux-amd64.tar.gz" | "${AWK}" '{print $2}' | "${SED}" 's|[\"\,]*||g') | "${TAR}" xzvf - -C /usr/local/bin
		fi
	fi
fi
