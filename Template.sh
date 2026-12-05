#!/bin/sh
#: Name:        Template.sh
#: Purpose:     You can use this script to edit the template for your chosen build
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       Template.sh [options]
#:              Template.sh [-h|--help]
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

edit_template_script="${BUILD_HOME}/helpers/templates/EditTemplate.sh"

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

"${edit_template_script}"

#You can set up one liners to access your templates for maximum expediency
#${BUILD_HOME}/helpers/templates/EditTemplate.sh vultr vultr1.tmpl  #This edits the first template on the vultr cloudhost
#${BUILD_HOME}/helpers/templates/EditTemplate.sh linode linode2.tmpl  #This edits the first template on the vultr cloudhost
#${BUILD_HOME}/helpers/templates/EditTemplate.sh exoscale exoscale3.tmpl  #This edits the first template on the vultr cloudhost
