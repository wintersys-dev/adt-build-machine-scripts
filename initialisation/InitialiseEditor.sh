#!/bin/sh
#: Name:        InitialiseEditor.sh
#: Purpose:     Provisions the ADT custom Vim configuration (/root/.vimrc-adt) and registers shell aliases in /root/.bashrc.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InitialiseEditor.sh [-h|--help]
#:              Parameters:
#:              None
#:              Environment:
#:              BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:              Dependencies:
#:              - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:              - External binaries: echo, grep, cut, cat, pwd
#:              Exit Codes:
#:              0          Custom Vim configuration initialised cleanly or already present
#:              1          Layout faults or missing build-machine configuration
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

# Resolve the build-machine toolkit root directory from the server tracking file
if [ -r /home/buildhome.dat ]
then
	BUILD_HOME="$(cat /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi

else
	"${ECHO}" "Build root configuration file missing at /home/buildhome.dat" >&2
	exit 1
fi

# Verify BUILD_HOME is set and points to a valid directory
if [ -z "${BUILD_HOME}" ] || [ ! -d "${BUILD_HOME}" ]
then
	"${ECHO}" "Build-machine toolkit root directory not found at ${BUILD_HOME}" >&2
	exit 1
fi

if [ "$(${PWD})" != "${BUILD_HOME}" ]
then
	cd "${BUILD_HOME}"
fi

#status () {
#        "${BUILD_HOME}/helpers/services/LogStatusMessages.sh" "${1}"
#}

vimrc_file="/root/.vimrc-adt"
bashrc_file="/root/.bashrc"

if [ ! -f "${vimrc_file}" ]
then
	#  status "Creating custom ADT Vim configuration at ${vimrc_file}"
	"${ECHO}" "Creating custom ADT Vim configuration at ${vimrc_file}"

#	"${CAT}" << 'EOF' > "${vimrc_file}"
#color elflord
#set clipboard=unnamedplus
#set mouse=r
#syntax on
#filetype indent on
#set smartindent
#set fo-=or
#autocmd BufRead,BufWritePre *.sh normal gg=G
#EOF

"${CAT}" << 'EOF' > "${vimrc_file}"
colorscheme elflord
syntax on
filetype plugin indent on

set autoindent
set clipboard=unnamedplus
set mouse=r
set nobackup
set formatoptions-=or

nnoremap <leader>p :set paste<CR>i
augroup PasteAutoOff
    autocmd!
    autocmd InsertLeave * set nopaste
augroup END 
EOF

	"${ECHO}" "alias vim='/usr/bin/vim -u /root/.vimrc-adt'" >> /root/.bashrc
	"${ECHO}" "alias vi='/usr/bin/vim -u /root/.vimrc-adt'" >> /root/.bashrc
fi

if [ ! -f "${bashrc_file}" ] || ! "${GREP}" -q "alias vim='/usr/bin/vim -u ${vimrc_file}'" "${bashrc_file}"
then
	"${ECHO}" "alias vim='/usr/bin/vim -u ${vimrc_file}'" >> "${bashrc_file}"
fi

if [ ! -f "${bashrc_file}" ] || ! "${GREP}" -q "alias vi='/usr/bin/vi -u ${vimrc_file}'" "${bashrc_file}"
then
	"${ECHO}" "alias vi='/usr/bin/vi -u ${vimrc_file}'" >> "${bashrc_file}"
fi
else
	status "Custom ADT Vim configuration already present at ${vimrc_file}, skipping"
	"${ECHO}" "Custom ADT Vim configuration already present at ${vimrc_file}, skipping"
fi

exit 0
