#!/bin/sh
#: Name:        ConfigureTemplate.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (ConfigureTemplate.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ConfigureTemplate.sh [options]
#:              ConfigureTemplate.sh [-h|--help]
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

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"
is_hardcore_build_script="${BUILD_HOME}/helpers/services/IsHardcoreBuild.sh"
override_template_script="${BUILD_HOME}/templatedconfigurations/OverrideTemplate.sh"
validate_template_script="${BUILD_HOME}/templatedconfigurations/ValidateTemplate.sh"

status () {
	"${log_status_messages_script}" "${1}"
}

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

cloudhost="${1}"
build_identifier="${2}"
selected_template="${3}"

if [ "$("${is_hardcore_build_script}")" != "1" ] && [ ! -f /root/PARAMETER ]
then
	status ""
	status "I have the following templates available for ${cloudhost}"
	status ""
	numberoftemplates="$(${LS} -l ${BUILD_HOME}/templatedconfigurations/templates/${cloudhost}/*.tmpl | ${WC} -l)"
	if [ "${numberoftemplates}" = "0" ]
	then
		status "There are no templates available, you will need to configure an appropriate template before the build can proceed"
		status "Terminating this attempt...."
		"${TOUCH}" /tmp/END_IT_ALL
	fi
	status "######################################################################"
	status "There are ${numberoftemplates} available template(s) for ${cloudhost}"
	status "######################################################################"
	status ""
	status "You can use one of these default templates or you can make your own and place it in the ${BUILD_HOME}/templatedconfigurations/templates/${cloudhost} directory"
	status "with the nomenclature, ${cloudhost}[templatenumber].tmpl"
	status ""
	status "#############AVAILABLE TEMPLATES#####################"

	"${LS}" -l ${BUILD_HOME}/templatedconfigurations/templates/${cloudhost} | "${GREP}" ".tmpl$" | "${AWK}" '{print NR  "> " $s}' | "${AWK}" '{print $NF}' > /tmp/templates

	"${SORT}" -V -o /tmp/sortedtemplates /tmp/templates

	templateid="1"
	status "You can edit these templates directly if you wish to alter the configurations"
	for template in $("${CAT}" /tmp/sortedtemplates)
	do
		status "###############################################################################################################"
		status "Template ID ${templateid}: ${template}"
		status "-----------------------------------------"
		templatebasename="$(${ECHO} ${template} | ${SED} 's/\.tmpl//g')"
		templatefile="${BUILD_HOME}/templatedconfigurations/templates/${cloudhost}/${templatebasename}.tmpl"
		templatedescription="$(${CAT} ${BUILD_HOME}/templatedconfigurations/templates/${cloudhost}/${templatebasename}.description)"
		status ""
		status "Template File: ${templatefile}"
		status ""
		status "Description: ${templatedescription}"
		status ""
		status "Press the <enter> key to see the next template or enter the template ID (${templateID}) to select this current template"
		read response

		while [ "${response}" != "${templateid}" ]  && [ "${response}" != "" ]
		do
			status "Sorry, that's not a valid input, try again..."
			read response
		done

		chosen="0"
		if [ "${response}" = "${templateid}" ]
		then
			chosen="1"
			selectedtemplate=${templateid}
			break
		fi
		templateid="$((templateid + 1))"
	done

	if [ "${chosen}" = "0" ]
	then
		status "#############AVAILABLE TEMPLATES#####################"
		status "Please enter a template number between 1 and ${numberoftemplates} to select the template that you want to use for the build process"
		read response
		wrong="1"
		selectedtemplate="0"
		while [ "${wrong}" = "1" ]
		do
			if [ -n "${response}" ] && [ "${response}" -eq "${response}" ] 2>/dev/null
			then
				if [ "${response}" -lt "1" ] || [ "${response}" -gt "${numberoftemplates}" ]
				then
					wrong="1"
				else
					wrong="0"
					selectedtemplate="${response}"
				fi
			fi
			if [ "${wrong}" = "1" ]
			then
				status "Sorry, that's not a valid template number. Please enter a number between 1 and ${numberoftemplates}"
				read response
			fi
		done
	fi

	status "You have selected template: ${selectedtemplate}"
	status "Press <enter> to continue"
	read x

	/bin/sh -n ${templatefile}

	if [ "$?" != "0" ]
	then
		status "There is a problem (syntax error) with your template (${templatefile}) please correct it and try again...."
		"${TOUCH}" /tmp/END_IT_ALL
	fi
elif [ "$("${is_hardcore_build_script}")" = "1" ] && [ ! -f /root/PARAMETER ]
then
	. ${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}/build_environment
	templatefile="${BUILD_HOME}/templatedconfigurations/templates/${cloudhost}/${cloudhost}${selectedtemplate}.tmpl"

	if [ ! -d ${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}/hardcoretemplates ]
	then
		"${MKDIR}" -p  ${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}/hardcoretemplates
	fi

	if [ -f ${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}/hardcoretemplates/${cloudhost}${selectedtemplate}.tmpl ]
	then
		"${MV}" ${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}/hardcoretemplates/${cloudhost}${selectedtemplate}.tmpl ${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}/hardcoretemplates/${cloudhost}${selectedtemplate}.tmpl.$$
	fi

	"${CP}" ${templatefile} ${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}/hardcoretemplates/${cloudhost}${selectedtemplate}.tmpl
	templatefile="${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}/hardcoretemplates/${cloudhost}${selectedtemplate}.tmpl"
	. "${override_template_script}"
elif [ "$("${is_hardcore_build_script}")" = "1" ] && [ -f /root/PARAMETER ]
then
	templatefile="${BUILD_HOME}/templatedconfigurations/templates/${cloudhost}/${cloudhost}${selected_template}.tmpl"
fi

"${SED}" -i '/BUILD_IDENTIFIER=/d' ${templatefile}
"${ECHO}" "export BUILD_IDENTIFIER=\"${build_identifier}\"" >> ${templatefile}

if [ "${cloudhost}" != "" ]
then
	"${SED}" -i '/CLOUDHOST=/d' ${templatefile}
	"${ECHO}" "export CLOUDHOST=\"${cloudhost}\"" >> ${templatefile}
fi

#load the environment from the template file
. ${templatefile}

if [ "$("${is_hardcore_build_script}")" != "1" ]
then
	"${validate_template_script}" ${templatefile}
fi

#Make it live
if [ ! -d ${BUILD_HOME}/runtime/${cloudhost}/${build_identifier} ]
then
	"${MKDIR}" -p ${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}
fi
"${CP}" ${templatefile} ${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}
"${ECHO}" ${templatefile} > ${BUILD_HOME}/runtime/current_template_name
