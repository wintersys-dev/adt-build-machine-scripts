#!/bin/sh
#: Name:        Log.sh
#: Purpose:     You can use this script to interact with the logging streams for your chosen build
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       Log.sh [options]
#:              Log.sh [-h|--help]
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

display_logging_streams_script="${BUILD_HOME}/helpers/services/DisplayLoggingStreams.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

#You can set yourself up with oneliners to access particular log or error streams this will provide you with rapid access to your build streams
#You should comment out the interactive call above and comment in a command like the ones shown below which are appropriate for you
#For example, if you ran this script ${BUILD_HOME}/Log.sh c 2 you would "cat" the error stream for "vultr" with build_identifier "crew"
#For example, if you ran this script ${BUILD_HOME}/Log.sh v 1 you would "edit" the output stream for "vultr" with build_identifier "crew"
#For example, if you ran this script ${BUILD_HOME}/Log.sh t 1 you would "tail" the output stream for "vultr" with build_identifier "crew"
#If you are running for linode (for example you would need to change this script up front according to the subsequent examples
#The actual log files are stored at ${BUILD_HOME}/runtime/<cloudhost>/<build_identifier>/logs

#${BUILD_HOME}/helpers/services/DisplayLoggingStreams.sh vultr test-build ${1} ${2}

"${display_logging_streams_script}" linode test-build ${1} ${2}
#${BUILD_HOME}/helpers/services/DisplayLoggingStreams.sh digitalocean test-build ${1} ${2}

#Defaults to interactive
if [ "$?" != "0" ]
then
	"${display_logging_streams_script}"
fi
