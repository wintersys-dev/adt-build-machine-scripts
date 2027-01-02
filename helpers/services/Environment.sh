#!/bin/sh
#: Name:        Environment.sh
#: Purpose:     Centralized POSIX binary path resolution for The Wintersys Agile Deployment Toolkit.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       . "${HOME}/helpers/services/Environment.sh"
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
# ------------------------------------------------------------------------------
# Global Execution Mode Overrides (Fail-Fast & Debug Tracing)
# ------------------------------------------------------------------------------
# 1. Fail-Fast Override: disables `set -e` when a user needs to bypass a non-fatal hurdle
if [ -n "${CLOUDHOST:-}" ] && [ -n "${BUILD_IDENTIFIER:-}" ]
then
        if [ -f "${BUILD_HOME}/${CLOUDHOST}/${BUILD_IDENTIFIER}/runtime/DISABLE_FAIL_FAST" ] 
        then
                set +e
        else
                set -e
        fi

        # 2. Debug Trace Override: enables `set -x` across all scripts without editing files
        if [ -f "${BUILD_HOME}/${CLOUDHOST}/${BUILD_IDENTIFIER}/runtime/ENABLE_DEBUG_TRACE" ] 
        then
                set -x
        fi
fi

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

ADDUSER="$(command -v adduser 2>/dev/null || printf '/usr/sbin/adduser')"
APT="$(command -v apt 2>/dev/null || printf '/usr/bin/apt')"
APTITUDE="$(command -v aptitude 2>/dev/null || printf '/usr/bin/aptitude')"
APT_GET="$(command -v apt-get 2>/dev/null || printf '/usr/bin/apt-get')"
AWK="$(command -v awk 2>/dev/null || printf '/usr/bin/awk')"
BASE64="$(command -v base64 2>/dev/null || printf '/usr/bin/base64')"
BASENAME="$(command -v basename 2>/dev/null || printf '/usr/bin/basename')"
BASH="$(command -v bash 2>/dev/null || printf '/usr/bin/bash')"
CAT="$(command -v cat 2>/dev/null || printf '/bin/cat')"
CHMOD="$(command -v chmod 2>/dev/null || printf '/bin/chmod')"
CHOWN="$(command -v chown 2>/dev/null || printf '/bin/chown')"
CHPASSWD="$(command -v chpasswd 2>/dev/null || printf '/usr/sbin/chpasswd')"
CLAMSCAN="$(command -v clamscan 2>/dev/null || printf '/usr/bin/clamscan')"
CLOUD_INIT="$(command -v cloud-init 2>/dev/null || printf '/usr/bin/cloud-init')"
CMP="$(command -v cmp 2>/dev/null || printf '/usr/bin/cmp')"
CP="$(command -v cp 2>/dev/null || printf '/bin/cp')"
CRONTAB="$(command -v crontab 2>/dev/null || printf '/usr/bin/crontab')"
CURL="$(command -v curl 2>/dev/null || printf '/usr/bin/curl')"
CUT="$(command -v cut 2>/dev/null || printf '/usr/bin/cut')"
DATE="$(command -v date 2>/dev/null || printf '/bin/date')"
DIFF="$(command -v diff 2>/dev/null || printf '/usr/bin/diff')"
DPKG="$(command -v dpkg 2>/dev/null || printf '/usr/bin/dpkg')"
EAT_MY_DATA="$(command -v eatmydata 2>/dev/null || printf '/usr/bin/eatmydata')"
ECHO="$(command -v echo 2>/dev/null || printf '/bin/echo')"
EGREP="$(command -v egrep 2>/dev/null || printf '/bin/egrep')"
ELINKS="$(command -v elinks 2>/dev/null || printf '/usr/bin/elinks')"
ENV="$(command -v env 2>/dev/null || printf '/usr/bin/env')"
EXO="$(command -v exo 2>/dev/null || printf '/usr/bin/exo')"
EXPR="$(command -v expr 2>/dev/null || printf '/usr/bin/expr')"
FGREP="$(command -v fgrep 2>/dev/null || printf '/usr/bin/fgrep')"
FIGLET="$(command -v figlet 2>/dev/null || printf '/usr/bin/figlet')"
FIND="$(command -v find 2>/dev/null || printf '/usr/bin/find')"
FOLD="$(command -v fold 2>/dev/null || printf '/usr/bin/fold')"
FRESHCLAM="$(command -v freshclam 2>/dev/null || printf '/usr/bin/freshclam')"
GIT="$(command -v git 2>/dev/null || printf '/usr/bin/git')"
GO="$(command -v go 2>/dev/null || printf '/usr/bin/go')"
GPASSWD="$(command -v gpasswd 2>/dev/null || printf '/usr/bin/gpasswd')"
GREP="$(command -v grep 2>/dev/null || printf '/bin/grep')"
GZIP="$(command -v gzip 2>/dev/null || printf '/bin/gzip')"
HEAD="$(command -v head 2>/dev/null || printf '/usr/bin/head')"
HOSTNAME="$(command -v hostname 2>/dev/null || printf '/bin/hostname')"
HOSTNAMECTL="$(command -v hostnamectl 2>/dev/null || printf '/usr/bin/hostnamectl')"
ID="$(command -v id 2>/dev/null || printf '/usr/bin/id')"
INSTALL="$(command -v install 2>/dev/null || printf '/usr/bin/install')"
IP6TABLES="$(command -v ip6tables 2>/dev/null || printf '/usr/sbin/ip6tables')"
IP6TABLES_SAVE="$(command -v ip6tables-save 2>/dev/null || printf '/usr/sbin/ip6tables-save')"
IPCALC="$(command -v ipcalc 2>/dev/null || printf '/usr/bin/ipcalc')"
IPTABLES="$(command -v iptables 2>/dev/null || printf '/usr/sbin/iptables')"
IPTABLES_SAVE="$(command -v iptables-save 2>/dev/null || printf '/usr/sbin/iptables-save')"
JQ="$(command -v jq 2>/dev/null || printf '/usr/bin/jq')"
KILL="$(command -v kill 2>/dev/null || printf '/usr/bin/kill')"
LEGO="$(command -v lego 2>/dev/null || printf '/usr/bin/lego')"
LN="$(command -v ln 2>/dev/null || printf '/bin/ln')"
LS="$(command -v ls 2>/dev/null || printf '/bin/ls')"
LYNX="$(command -v lynx 2>/dev/null || printf '/usr/bin/lynx')"
MAIL="$(command -v mail 2>/dev/null || printf '/usr/bin/mail')"
MAIL_="$(command -v mail. 2>/dev/null || printf '/usr/bin/mail.')"
MAKE="$(command -v make 2>/dev/null || printf '/usr/bin/make')"
MKDIR="$(command -v mkdir 2>/dev/null || printf '/bin/mkdir')"
MKPASSWD="$(command -v mkpasswd 2>/dev/null || printf '/usr/bin/mkpasswd')"
MKTEMP="$(command -v mktemp 2>/dev/null || printf '/bin/mktemp')"
MV="$(command -v mv 2>/dev/null || printf '/bin/mv')"
NALA="$(command -v nala 2>/dev/null || printf '/usr/bin/nala')"
NETPLAN="$(command -v netplan 2>/dev/null || printf '/usr/sbin/netplan')"
NICE="$(command -v nice 2>/dev/null || printf '/usr/bin/nice')"
OPENSSL="$(command -v openssl 2>/dev/null || printf '/usr/bin/openssl')"
PINKY="$(command -v pinky 2>/dev/null || printf '/usr/bin/pinky')"
PIPX="$(command -v pipx 2>/dev/null || printf '/usr/bin/pipx')"
PRINTF="$(command -v printf 2>/dev/null || printf '/usr/bin/printf')"
PWD="$(command -v pwd 2>/dev/null || printf '/usr/bin/pwd')"
PYTHON="$(command -v python 2>/dev/null || printf '/usr/bin/python')"
PYTHON3="$(command -v python3 2>/dev/null || printf '/usr/bin/python3')"
RCLONE="$(command -v rclone 2>/dev/null || printf '/usr/bin/rclone')"
READLINK="$(command -v readlink 2>/dev/null || printf '/usr/bin/readlink')"
RM="$(command -v rm 2>/dev/null || printf '/bin/rm')"
S3CMD="$(command -v s3cmd 2>/dev/null || printf '/usr/bin/s3cmd')"
S5CMD="$(command -v s5cmd 2>/dev/null || printf '/usr/bin/s5cmd')"
SCP="$(command -v scp 2>/dev/null || printf '/usr/bin/scp')"
SED="$(command -v sed 2>/dev/null || printf '/bin/sed')"
SENDEMAIL="$(command -v sendemail 2>/dev/null || printf '/usr/bin/sendemail')"
SENDEMAIL_="$(command -v sendemail. 2>/dev/null || printf '/usr/bin/sendemail.')"
SERVICE="$(command -v service 2>/dev/null || printf '/usr/sbin/service')"
SHA256SUM="$(command -v sha256sum 2>/dev/null || printf '/usr/bin/sha256sum')"
SHUF="$(command -v shuf 2>/dev/null || printf '/usr/bin/shuf')"
SHUTDOWN="$(command -v shutdown 2>/dev/null || printf '/usr/sbin/shutdown')"
SLEEP="$(command -v sleep 2>/dev/null || printf '/bin/sleep')"
SORT="$(command -v sort 2>/dev/null || printf '/usr/bin/sort')"
SSH="$(command -v ssh 2>/dev/null || printf '/usr/bin/ssh')"
SSH_KEYGEN="$(command -v ssh-keygen 2>/dev/null || printf '/usr/bin/ssh-keygen')"
SSH_KEYSCAN="$(command -v ssh-keyscan 2>/dev/null || printf '/usr/bin/ssh-keyscan')"
STAT="$(command -v stat 2>/dev/null || printf '/usr/bin/stat')"
STTY="$(command -v stty 2>/dev/null || printf '/usr/bin/stty')"
SUDO="$(command -v sudo 2>/dev/null || printf '/usr/bin/sudo')"
SYSTEMCTL="$(command -v systemctl 2>/dev/null || printf '/usr/bin/systemctl')"
TAIL="$(command -v tail 2>/dev/null || printf '/bin/tail')"
TAR="$(command -v tar 2>/dev/null || printf '/bin/tar')"
TEE="$(command -v tee 2>/dev/null || printf '/usr/bin/tee')"
TOUCH="$(command -v touch 2>/dev/null || printf '/bin/touch')"
TPUT="$(command -v tput 2>/dev/null || printf '/usr/bin/tput')"
TR="$(command -v tr 2>/dev/null || printf '/usr/bin/tr')"
UFW="$(command -v ufw 2>/dev/null || printf '/usr/sbin/ufw')"
UNIQ="$(command -v uniq 2>/dev/null || printf '/usr/bin/uniq')"
UNZIP="$(command -v unzip 2>/dev/null || printf '/usr/bin/unzip')"
VI="$(command -v vi 2>/dev/null || printf '/usr/bin/vi')"
VULTR="$(command -v vultr 2>/dev/null || printf '/usr/bin/vultr')"
VULTR_CLI="$(command -v vultr-cli 2>/dev/null || printf '/usr/bin/vultr-cli')"
W3M="$(command -v w3m 2>/dev/null || printf '/usr/bin/w3m')"
WC="$(command -v wc 2>/dev/null || printf '/usr/bin/wc')"
WGET="$(command -v wget 2>/dev/null || printf '/usr/bin/wget')"
WHEREIS="$(command -v whereis 2>/dev/null || printf '/usr/bin/whereis')"
WHOAMI="$(command -v whoami 2>/dev/null || printf '/usr/bin/whoami')"
YES="$(command -v yes 2>/dev/null || printf '/usr/bin/yes')"
