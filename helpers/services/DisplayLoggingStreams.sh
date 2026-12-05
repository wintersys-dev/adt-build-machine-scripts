#!/bin/sh
#: Name:        DisplayLoggingStreams.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (DisplayLoggingStreams.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       DisplayLoggingStreams.sh [options]
#:              DisplayLoggingStreams.sh [-h|--help]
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

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

if [ "${1}" != "" ] && [ "${2}" != "" ] && [ "${3}" != "" ]  && [ "${4}" != "" ]
then
	CLOUDHOST="${1}"
	BUILD_IDENTIFIER="${2}"
	response="${3}"
	response1="${4}"
else
	"${ECHO}" "Which cloudhost do you want to view logs for DigitalOcean (do), Exoscale (exo), Linode (lin) or Vultr (vul)"
	"${ECHO}" "Please type one of do, exo, lin, vul"
	read cloudhost
fi

if [ "${cloudhost}" = "do" ] || [ "${CLOUDHOST}" = "do" ]
then
	CLOUDHOST="digitalocean"
elif [ "${cloudhost}" = "exo" ] || [ "${CLOUDHOST}" = "exo" ]
then
	CLOUDHOST="exoscale"
elif [ "${cloudhost}" = "lin" ] || [ "${CLOUDHOST}" = "lin" ]
then
	CLOUDHOST="linode"
elif [ "${cloudhost}" = "vul" ] || [ "${CLOUDHOST}" = "vul" ]
then
	CLOUDHOST="vultr"
fi

if [ "${CLOUDHOST}" != "$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST)" ]
then
	"${ECHO}" "Your chosen cloudhost provider is different to your active cloudhost provider on this build machine"
	"${ECHO}" "Do you want to set your chosen cloudhost to be the active cloudhost provider (Y|y)"
	read response
	if [ "${response}" = "Y" ] || [ "${response}" = "y" ]
	then
		"${ECHO}" "${CLOUDHOST}" > ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST
	fi
fi

if [ "${BUILD_IDENTIFIER}" = "" ]
then
	"${ECHO}" "What is the build identifier you want to connect to?"
	"${ECHO}" "You have these builds to choose from: "

	"${LS}" ${BUILD_HOME}/runtime/${CLOUDHOST}

	"${ECHO}" "Please enter the name of the build of the server you wish to connect with"
	read BUILD_IDENTIFIER
fi

if [ "${response}" = "" ]
then
	"${ECHO}" "tail (t) or cat (c) or vim (v)"
	read response
fi

if [ "${response1}" = "" ]
then
	"${ECHO}" "Do you want out (1) or err (2) or stat (3)"
	read response1
fi

error_stream="$(${LS} -ltr ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs | ${GREP} build_error_stream.log$ | ${TAIL} -1 | ${AWK} '{print $NF}')"
output_stream="$(${LS} -ltr ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs | ${GREP} build_output_stream.log$ | ${TAIL} -1 | ${AWK} '{print $NF}')"
status_stream="$(${LS} -ltr ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs | ${GREP} build_status_stream.log$ | ${TAIL} -1 | ${AWK} '{print $NF}')"

if [ "${response1}" = "1" ]
then
	if [ "${response}" = "t" ]
	then
		"${TAIL}" -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/${output_stream}
	elif [ "${response}" = "c" ]
	then
		"${CAT}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/${output_stream}
	elif [ "${response}" = "v" ]
	then
		"${VI}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/${output_stream}
	fi
elif [ "${response1}" = "2" ]
then
	if [ "${response}" = "t" ]
	then
		"${TAIL}" -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/${error_stream}
	elif [ "${response}" = "c" ]
	then
		"${CAT}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/${error_stream}
	elif [ "${response}" = "v" ]
	then
		"${VI}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/${error_stream}
	fi
elif [ "${response1}" = "3" ]
then
	if [ "${response}" = "t" ]
	then
		"${TAIL}" -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/${status_stream}
	elif [ "${response}" = "c" ]
	then
		"${CAT}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/${status_stream}
	elif [ "${response}" = "v" ]
	then
		"${VI}" ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/logs/${status_stream}
	fi
fi
