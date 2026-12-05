#!/bin/sh
#: Name:        GenerateHardcoreUserDataScript.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (GenerateHardcoreUserDataScript.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       GenerateHardcoreUserDataScript.sh [options]
#:              GenerateHardcoreUserDataScript.sh [-h|--help]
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

override_script_script="${BUILD_HOME}/templatedconfigurations/templateoverrides/OverrideScript.sh"
override_script_linode_script="${BUILD_HOME}/templatedconfigurations/templateoverrides/OverrideScriptLinode.sh"
hardcore_adt_wrapper_script="./HardcoreADTWrapper.sh"

if [ ! -f ./GenerateHardcoreUserDataScript.sh ]
then
	"${ECHO}" "Sorry, this script has to be run from the ${BUILD_HOME}/helpers/templates subdirectory"
	exit
fi

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

user="$(${PWD} | ${AWK} -F'/' '{print $3}')"
"${CHOWN}" -R ${user} ${BUILD_HOME}/.
"${CHMOD}" -R 700 ${BUILD_HOME}/.

if [ "${1}" != "stack" ]
then
	baseoverridescript="${override_script_script}"
else
	baseoverridescript="${override_script_linode_script}"
fi

"${ECHO}" "Override scripts that you have generated are:"
"${ECHO}" "#########################################################"
"${LS}" ${BUILD_HOME}/overridescripts/*.tmpl | "${AWK}" -F'/' '{print $NF}'
"${ECHO}" "#########################################################"

"${ECHO}" "Please enter the exact name of one of them to use it for your user data"
read overridescript

while [ ! -f ${BUILD_HOME}/overridescripts/${overridescript} ]
do
	"${ECHO}" "I can't seem to find that script, please enter its name again or <ctrl-c> to exit"
	read overridescript
done

"${ECHO}" "Please enter a discriptive name for your userdata script"
read userdatascript

while [ "${userdatascript}" = "" ]
do
	"${ECHO}" "Your userdata script needs a name"
	"${ECHO}" "Please enter a discriptive name for your userdata script"
	read userdatascript
done

configurationsettings="${BUILD_HOME}/overridescripts/${overridescript}"
configurationsettings_stack="${BUILD_HOME}/overridescripts/${overridescript}.stack"

if [ -f ${configurationsettings_stack} ]
then
	"${SED}" -i '/^export/d' ${configurationsettings_stack}
fi

if [ ! -d ${BUILD_HOME}/userdatascripts ]
then
	"${MKDIR}" ${BUILD_HOME}/userdatascripts
fi

"${CP}" ${baseoverridescript} ${BUILD_HOME}/userdatascripts/${userdatascript}

if [ "${1}" != "stack" ]
then
	"${SED}" -i "s;#XXXECHOZZZ;${ECHO} ';g" ${BUILD_HOME}/userdatascripts/${userdatascript}
	"${SED}" -e '/#XXXYYYZZZ/ {' -e "r ${configurationsettings}" -e 'd' -e '}' -i ${BUILD_HOME}/userdatascripts/${userdatascript}
	"${SED}" -i "s;#XXXROOTENVZZZ;  ' \>\> /root/Environment.env;g" ${BUILD_HOME}/userdatascripts/${userdatascript}
	"${SED}" -e '/#XXXYYYZZZ/ {' -e "r ${configurationsettings}" -e 'd' -e '}' -i ${BUILD_HOME}/userdatascripts/${userdatascript}
else
	if [ -f ${configurationsettings_stack} ]
	then
		"${SED}" -e '/#XXXSTACKYYY/ {' -e "r ${configurationsettings_stack}" -e 'd' -e '}' -i ${BUILD_HOME}/userdatascripts/${userdatascript}
		"${SED}" -i "s/^export/#export/g" ${BUILD_HOME}/userdatascripts/${userdatascript}
	fi
fi

"${ECHO}" "cd adt-build-machine-scripts

. "${hardcore_adt_wrapper_script}"" >> ${BUILD_HOME}/userdatascripts/${userdatascript}

if [ "${1}" != "stack" ]
then
	"${ECHO}" "Your generated build script is at: ${BUILD_HOME}/userdatascripts/${userdatascript}"
else
	"${ECHO}" "Your generated linode specific stack script is at: ${BUILD_HOME}/userdatascripts/${userdatascript}"
fi
