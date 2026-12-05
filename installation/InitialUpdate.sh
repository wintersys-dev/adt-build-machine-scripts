#!/bin/sh
#: Name:        InitialUpdate.sh
#: Purpose:     This script will perform a software update it is called during the intial build phase
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialUpdate.sh [options]
#:              InitialUpdate.sh [-h|--help]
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

if [ "$(${GREP} "^PACKAGEMANAGER:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $NF}')" = "apt" ]
then
	if [ "${buildos}" = "ubuntu" ]
	then
		"${YES}" | "${DPKG}" --configure -a
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 install -y -qq apt-utils
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 -qq -y update --allow-change-held-packages
	fi

	if [ "${buildos}" = "debian" ]
	then
		"${YES}" | "${DPKG}" --configure -a
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 install -y -qq apt-utils
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 -qq -y update --allow-change-held-packages
	fi
fi

if [ "$(${GREP} "^PACKAGEMANAGER:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $NF}')" = "apt-get" ]
then
	if [ "${buildos}" = "ubuntu" ]
	then
		"${YES}" | "${DPKG}" --configure -a
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 install -y -qq apt-utils
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 -qq -y update --allow-change-held-packages
	fi

	if [ "${buildos}" = "debian" ]
	then
		"${YES}" | "${DPKG}" --configure -a
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 install -y -qq apt-utils
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 -qq -y update --allow-change-held-packages
	fi
fi

if [ "$(${GREP} "^PACKAGEMANAGER:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $NF}')" = "nala" ]
then
	if [ "${buildos}" = "ubuntu" ]
	then
		"${YES}" | "${DPKG}" --configure -a
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 install -y -qq apt-utils
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 install -y -qq nala
		"${NALA}" fetch --fetches 2 --auto -y
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 -qq -y update --allow-change-held-packages
	fi

	if [ "${buildos}" = "debian" ]
	then
		"${YES}" | "${DPKG}" --configure -a
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 install -y -qq apt-utils
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 install -y -qq nala
		"${NALA}" fetch --fetches 2 --auto -y
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 -qq -y update --allow-change-held-packages
	fi
fi

if [ "$(${GREP} "^PACKAGEMANAGER:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $NF}')" = "aptitude" ]
then
	if [ "${buildos}" = "ubuntu" ]
	then
		"${YES}" | "${DPKG}" --configure -a
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 install -y -qq apt-utils
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 install -y -qq aptitude
	fi

	if [ "${buildos}" = "debian" ]
	then
		"${YES}" | "${DPKG}" --configure -a
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 install -y -qq apt-utils
		DEBIAN_FRONTEND=noninteractive "${APT_GET}" -o DPkg::Lock::Timeout=-1 install -y -qq aptitude
	fi
fi
