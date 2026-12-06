#!/bin/sh
#: Name:        GenerateOverrideTemplate.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (GenerateOverrideTemplate.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       GenerateOverrideTemplate.sh [options]
#:              GenerateOverrideTemplate.sh [-h|--help]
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

validate_template_script="${BUILD_HOME}/templatedconfigurations/ValidateTemplate.sh"

if [ ! -f  ./GenerateOverrideTemplate.sh ]
then
	"${ECHO}" "Sorry, this script has to be run from the ${BUILD_HOME}/helpers/templates subdirectory"
	exit
fi

text_reset="$(${TPUT} sgr0)"
green="$(${TPUT} setaf 2)"

"${ECHO}" "############################################################################################################"
"${ECHO}" "WARNING: THERE IS NO SANITY CHECKING IF YOU USE THIS SCRIPT WHICH MEANS THAT IF YOU ENTER ANYTHING INCORRECT"
"${ECHO}" "YOU WON'T FIND OUT ABOUT IT UNTIL YOU CONFIGURE A BUILD USING THE OUTPUT FROM THIS SCRIPT AND THE BUILD FAILS"
"${ECHO}" "AT THE END, THIS SCRIPT WILL OUTPUT ITS CONFIGURATION AND YOU CAN TAKE A COPY OF THE OUTPUT AND STORE IT ON YOUR LAPTOP OR DESKTOP"
"${ECHO}" "FOR USE IN CURRENT AND FUTURE DEPLOYMENTS"
"${ECHO}" "BE AWARE THAT THE OUTPUT GENERATED WILL CONTAIN SENSITIVE INFORMATION WHICH YOU NEED TO KEEP SECURE"
"${ECHO}" "############################################################################################################"
"${ECHO}" "Press <enter> to continue"
read x

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

"${ECHO}" "Which Cloudhost are you using? 1) Digital Ocean 2) Exoscale 3) Linode 4) Vultr. Please Enter the number for your cloudhost"
read response
if [ "${response}" = "1" ]
then
	CLOUDHOST="digitalocean"
elif [ "${response}" = "2" ]
then
	CLOUDHOST="exoscale"
elif [ "${response}" = "3" ]
then
	CLOUDHOST="linode"
elif [ "${response}" = "4" ]
then
	CLOUDHOST="vultr"
else
	"${ECHO}" "Unrecognised  cloudhost. Exiting ...."
	exit
fi

"${ECHO}" "Please tell us which template you wish to override"
no_templates="$(${WC} -l ${BUILD_HOME}/templatedconfigurations/templates/${CLOUDHOST}/templatemenu.md | ${AWK} '{print $1}')"
"${CAT}" ${BUILD_HOME}/templatedconfigurations/templates/${CLOUDHOST}/templatemenu.md
"${ECHO}" "Please input a number between 1 and ${no_templates} to select a template to override"
read choice
if [ "${choice}" -gt "0" ] && [ "${choice}" -le "${no_templates}" ]
then
	template="${choice}"
else
	"${ECHO}" "Invalid input...exiting"
	exit
fi
override_script="${BUILD_HOME}/templatedconfigurations/templates/${CLOUDHOST}/${CLOUDHOST}${template}.tmpl"
new_override_script="/tmp/${CLOUDHOST}${template}"

if [ -f ${new_override_script} ]
then
	"${RM}" ${new_override_script}
fi

if [ -f ${new_override_script}.stack ]
then
	"${RM}" ${new_override_script}.stack
fi

"${ECHO}" "# <UDF name=\"SELECTED_TEMPLATE\" label=\"The number of the template you are using\" />" >> ${new_override_script}.stack

"${ECHO}" "Press <enter to begin>"
read x

mandatory_processed="0"
prompt="1"

while [ "${mandatory_processed}" -lt "2" ]
do
	while read line
	do
		if [ "${mandatory_processed}" = "0" ]
		then
			process_line="$(${ECHO} ${line} | ${GREP} "MANDATORY" | ${GREP} "^export")"
		else
			process_line="$(${ECHO} ${line} | ${GREP} -v "MANDATORY" | ${GREP} "^export" | ${GREP} -v 'NOT REQUIRED')"
		fi

		if [ "${process_line}" != "" ]
		then
			live_variable="$(${ECHO} ${line} | ${AWK} -F'=' '{print $1}' | "${AWK}" '{print $2}')"
			current_value="$(${ECHO} ${line} | ${AWK} -F'"' '{print $2}')"

			if [ "${prompt}" = "1" ]
			then
				"${ECHO}" "############################################################################################"
				"${ECHO}" "Explanation from the specification regarding this variable:"
				"${ECHO}" "############################################################################################"
				"${SED}" "/### ${live_variable}/,/----/!d;/----/q" ${BUILD_HOME}/specifications/specification.md
				live_variable_green=$("${ECHO}" "${green}${live_variable}${text_reset}")
				"${ECHO}" 'Found a variable "'${live_variable_green}'" what do you want to set it to?'
				current_value="$(${GREP} -w "^export ${live_variable}=" ${override_script} | ${AWK} -F'"' '"{print $2}"' | "${AWK}" -F'"' '{print $2}')"
				current_value_green=$("${ECHO}" "${green}${current_value}${text_reset}")
				"${ECHO}" 'Its current value is "'${current_value_green}'" press <enter> to retain "reset" to erase, otherwise enter a new value now'
				read setting < /dev/tty
				"${ECHO}" "OK, thanks..."
				"${ECHO}"
				"${ECHO}"
				"${ECHO}"
				"${ECHO}"
			fi

			if [ "${setting}" != "" ]
			then
				if [ "${setting}" = "reset" ]
				then
					setting=""
				fi
				"${ECHO}" 'export '${live_variable}'="'${setting}'"' >> ${new_override_script}
				display_name="$(${ECHO} ${live_variable} | ${SED} 's/_/ /g')"
				if [ "${mandatory_processed}" = "0" ]
				then
					"${ECHO}" '# <UDF name="'${live_variable}'" label="'${display_name}'" />' >> ${new_override_script}.stack
				else
					"${ECHO}" '# <UDF name="'${live_variable}'" label="'${display_name}'" default="'${setting}'" />' >> ${new_override_script}.stack
				fi
			else
				"${ECHO}" 'export '${live_variable}'="'${current_value}'"' >> ${new_override_script}
				display_name="$(${ECHO} ${live_variable} | ${SED} 's/_/ /g')"
				if [ "${mandatory_processed}" = "0" ]
				then
					"${ECHO}" '# <UDF name="'${live_variable}'" label="'${display_name}'" />' >> ${new_override_script}.stack
				else
					"${ECHO}" '# <UDF name="'${live_variable}'" label="'${display_name}'" default="'${current_value}'" />' >> ${new_override_script}.stack
				fi
			fi
		fi
	done < ${override_script}

	if [ "${mandatory_processed}" = "0" ]
	then
		"${ECHO}" "###################################################################################################################################"
		"${ECHO}" "Do you want to review the rest of the variables that are being used or do you want to accept the default template values"
		"${ECHO}" "If you want to change machine sizes or regions for example, you need to change them here so that they override the templated values"
		"${ECHO}" "###################################################################################################################################"
		"${ECHO}" "Enter 'y' or 'Y' if you wish to review/override the rest of the variables used by this template, 'N' or 'n' will use the default settings"
		read response

		while [ "$(${ECHO} "Y y N n" | ${GREP} "${response}")" = "" ]
		do
			"${ECHO}" "That is not a valid response, please try again....."
			read response
		done

		if [ "${response}" != "y" ] && [ "${response}" != "Y" ]
		then
			prompt="0"
		fi
		if [ "${1}" = "stack" ]
		then
			"${ECHO}" "Variables marked mandatory written to ${new_override_script}.stack"
			"${ECHO}" "##############################################################################" >> ${new_override_script}.stack
		else
			"${ECHO}" "Variables marked mandatory written to ${new_override_script}"
			"${ECHO}" "##############################################################################" >> ${new_override_script}
		fi
	fi
	mandatory_processed="$((mandatory_processed + 1))"
done

if [ ! -d ${BUILD_HOME}/overridescripts ]
then
	"${MKDIR}" ${BUILD_HOME}/overridescripts
fi

if [ -f ${BUILD_HOME}/overridescripts/${CLOUDHOST}${template}override.tmpl ]
then
	"${MV}" ${BUILD_HOME}/overridescripts/${CLOUDHOST}${template}override.tmpl  ${BUILD_HOME}/overridescripts/${CLOUDHOST}${template}override.tmpl.$$
fi

"${MV}" ${new_override_script} ${BUILD_HOME}/overridescripts/${CLOUDHOST}${template}override.tmpl
"${MV}" ${new_override_script}.stack ${BUILD_HOME}/overridescripts/${CLOUDHOST}${template}override.tmpl.stack

"${ECHO}" "About to validate the override script that has been generated. Press <enter to continue>"
read x

"${validate_template_script}" ${BUILD_HOME}/overridescripts/${CLOUDHOST}${template}override.tmpl ${BUILD_HOME}

"${ECHO}" "######################################################################################################################"
"${ECHO}" "Cheers. Your configuration has been written to: ${BUILD_HOME}/overridescripts/${CLOUDHOST}${template}override.tmpl and ${BUILD_HOME}/overridescripts/${CLOUDHOST}${template}override.tmpl.stack "
"${ECHO}" "You should meticulously review this configuration file before deploying."
"${ECHO}" "You can edit and make changes to this configuration file as you desire but keep it with the same filename to deploy it"
"${ECHO}" "######################################################################################################################"
