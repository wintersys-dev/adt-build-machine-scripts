#!/bin/sh
#: Name:        get_release_asset.sh
#: Purpose:     Delegates GitHub release asset downloads directly to the REST API worker (zero gh CLI dependency).
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     1.0
#:
#: Usage:       get_release_asset.sh <repository_name> <repository_ownername> <release_tag> <asset_name> <output_path>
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
set -e

if [ -r /home/buildhome.dat ]
then
	BUILD_HOME="$(cat /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"
else
	"${ECHO}" "Application framework configuration file missing at /home/buildhome.dat" >&2
	exit 1
fi

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"

status()
{
	"${log_status_messages_script}" "${1}" 2>/dev/null >&2
}

if [ -z "${1:-}" ] || [ -z "${2:-}" ] || [ -z "${3:-}" ] || [ -z "${4:-}" ] || [ -z "${5:-}" ]
then
	status "Error: Repository name, owner, release tag, asset name, and output path are required."
	exit 1
fi

api_get_asset_script="${BUILD_HOME}/services/git/github/api/get_release_asset.sh"

if [ ! -x "${api_get_asset_script}" ]
then
	status "Error: Executable REST API asset retrieval script not found at ${api_get_asset_script}"
	exit 1
fi

exec "${api_get_asset_script}" "${1}" "${2}" "${3}" "${4}" "${5}"
