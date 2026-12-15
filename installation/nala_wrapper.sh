#!/bin/sh
#: Name:        nala_wrapper.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (nala_wrapper.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.5
#:
#: Usage:       nala_wrapper.sh [--refresh-cache] [--cache-ttl <days>] [options]
#:              nala_wrapper.sh [-h|--help]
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

if [ -r /home/homedir.dat ]
then
        HOME="$(cat /home/homedir.dat)"
        [ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"

        if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
        then
                "${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
                exit 0
        fi
fi

set -x

# Parse and strip wrapper-specific flags (--refresh-cache, --cache-ttl)
REFRESH_CACHE="${REFRESH_PKG_CACHE:-0}"
CACHE_TTL_DAYS="${PKG_CACHE_TTL_DAYS:-7}"

ARG_COUNT=$#
I=0
while [ "${I}" -lt "${ARG_COUNT}" ]
do
        ARG="$1"
        shift
        I=$((I + 1))

        if [ "${ARG}" = "--refresh-cache" ]
        then
                REFRESH_CACHE=1
        elif [ "${ARG}" = "--cache-ttl" ] && [ "${I}" -lt "${ARG_COUNT}" ]
        then
                CACHE_TTL_DAYS="$1"
                shift
                I=$((I + 1))
        else
                set -- "$@" "${ARG}"
        fi
done

CACHE_TTL_SECONDS=$((CACHE_TTL_DAYS * 86400))

# Wait for another package manager process to finish.
while "${FUSER:-/usr/bin/fuser}" /var/lib/dpkg/lock-frontend >/dev/null 2>&1
do
        "${ECHO:-echo}" "Waiting for another package manager process to complete..."
        "${SLEEP:-sleep}" 5
done

# --- S3 Cross-Machine Read-Through Cache with TTL ---
CACHE_BUCKET="adt-pkg-cache"
APT_ARCHIVES="/var/cache/apt/archives"
APT_LISTS="/var/lib/apt/lists"
TMP_CACHE="/tmp/nala-cache-$$"
CACHE_HIT=0
IS_INSTALL=0

DS_OPS="${HOME}/services/datastore/operations"
[ ! -d "${DS_OPS}" ] && DS_OPS="${HOME}/providerscripts/datastore"

if [ "${1}" = "install" ] && [ -x "${DS_OPS}/MountDatastore.sh" ]
then
        IS_INSTALL=1
        OS_CODENAME="$("${AWK:-/usr/bin/awk}" -F= '/^VERSION_CODENAME=/{print $2}' /etc/os-release 2>/dev/null || "${ECHO:-echo}" "linux")"
        CACHE_KEY="$(printf "%s:%s" "${OS_CODENAME}" "$*" | "${SHA256SUM:-/usr/bin/sha256sum}" | "${AWK:-/usr/bin/awk}" '{print $1}')"
        CACHE_FILE="${OS_CODENAME}-${CACHE_KEY}.tar.gz"

        "${MKDIR:-/bin/mkdir}" -p "${TMP_CACHE}/archives" "${TMP_CACHE}/lists"
        "${DS_OPS}/MountDatastore.sh" "${CACHE_BUCKET}" "distributed" >/dev/null 2>&1 || true

        if [ "${REFRESH_CACHE}" -eq 1 ]
        then
                "${ECHO:-echo}" "INFO: Forced cache refresh (${CACHE_FILE}). Updating package lists and bypassing S3 cache..."
                "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" update
        elif "${DS_OPS}/GetFromDatastore.sh" "${CACHE_BUCKET}" "${CACHE_FILE}" "${TMP_CACHE}" "local" >/dev/null 2>&1 && [ -f "${TMP_CACHE}/${CACHE_FILE}" ]
        then
                "${TAR:-/bin/tar}" -xzf "${TMP_CACHE}/${CACHE_FILE}" -C "${TMP_CACHE}"
                NOW_EPOCH="$("${DATE:-/bin/date}" +%s)"
                CREATED_EPOCH="$(cat "${TMP_CACHE}/created_at" 2>/dev/null || "${ECHO:-echo}" 0)"
                CACHE_AGE=$((NOW_EPOCH - CREATED_EPOCH))

                if [ "${CACHE_TTL_DAYS}" -gt 0 ] && [ "${CACHE_AGE}" -gt "${CACHE_TTL_SECONDS}" ]
                then
                        "${ECHO:-echo}" "INFO: S3 cache EXPIRED (${CACHE_FILE}, age: $((CACHE_AGE / 86400))d > TTL: ${CACHE_TTL_DAYS}d). Refreshing from upstream..."
                        "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                        DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" update
                else
                        "${ECHO:-echo}" "INFO: S3 cache HIT (${CACHE_FILE}, age: $((CACHE_AGE / 86400))d <= TTL: ${CACHE_TTL_DAYS}d). Restoring archives and apt lists..."
                        "${CP:-/bin/cp}" -f "${TMP_CACHE}/archives/"*.deb "${APT_ARCHIVES}/" 2>/dev/null || true
                        "${CP:-/bin/cp}" -rf "${TMP_CACHE}/lists/"* "${APT_LISTS}/" 2>/dev/null || true
                        CACHE_HIT=1
                fi
        else
                "${ECHO:-echo}" "INFO: S3 cache MISS (${CACHE_FILE}). Cleaning local archives before fresh fetch..."
                "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
        fi
fi

# Retry configuration.
MAX_RETRIES=5
RETRY_COUNT=0
COMMAND_STATUS=0

while [ "${RETRY_COUNT}" -lt "${MAX_RETRIES}" ]
do
        RETRY_COUNT=$((RETRY_COUNT + 1))
        NALA_CMD_STATUS=0

        if [ "${IS_INSTALL}" -eq 1 ]
        then
                # Keep .deb files on disk so they can be packaged into the S3 cache
                DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" "$@" -o APT::Keep-Downloaded-Packages="true" || NALA_CMD_STATUS=$?
        else
                DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" "$@" || NALA_CMD_STATUS=$?
        fi

        if [ "${NALA_CMD_STATUS}" -eq 0 ]
        then
                # On a cache miss, expired bundle, or forced refresh, snapshot archives + apt lists + timestamp to S3
                if [ "${IS_INSTALL}" -eq 1 ] && [ "${CACHE_HIT}" -eq 0 ] && ls "${APT_ARCHIVES}"/*.deb >/dev/null 2>&1
                then
                        "${ECHO:-echo}" "INFO: Uploading .deb archives and apt lists (${CACHE_FILE}) to S3 cache..."
                        "${RM:-/bin/rm}" -rf "${TMP_CACHE}/archives" "${TMP_CACHE}/lists"
                        "${MKDIR:-/bin/mkdir}" -p "${TMP_CACHE}/archives" "${TMP_CACHE}/lists"
                        "${DATE:-/bin/date}" +%s > "${TMP_CACHE}/created_at"
                        "${CP:-/bin/cp}" -f "${APT_ARCHIVES}/"*.deb "${TMP_CACHE}/archives/"
                        "${CP:-/bin/cp}" -rf "${APT_LISTS}/"* "${TMP_CACHE}/lists/" 2>/dev/null || true
                        "${RM:-/bin/rm}" -rf "${TMP_CACHE}/lists/partial" "${TMP_CACHE}/lists/lock"
                        "${TAR:-/bin/tar}" -czf "${TMP_CACHE}/${CACHE_FILE}" -C "${TMP_CACHE}" created_at archives lists
                        "${DS_OPS}/PutToDatastore.sh" "${CACHE_BUCKET}" "${TMP_CACHE}/${CACHE_FILE}" "" "distributed" "no" >/dev/null 2>&1 || true
                        "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                fi

                "${RM:-/bin/rm}" -rf "${TMP_CACHE}"
                "${ECHO:-echo}" "SUCCESS: Nala command completed successfully."
                exit 0
        else
                COMMAND_STATUS="${NALA_CMD_STATUS}"
                "${ECHO:-echo}" "WARNING: Nala command failed (attempt ${RETRY_COUNT}/${MAX_RETRIES}, exit code: ${COMMAND_STATUS})."

                if [ "${RETRY_COUNT}" -lt "${MAX_RETRIES}" ]
                then
                        "${ECHO:-echo}" "Retrying in 5 seconds..."
                        "${SLEEP:-sleep}" 5
                fi
        fi
done

"${RM:-/bin/rm}" -rf "${TMP_CACHE}"
"${ECHO:-echo}" "ERROR: Nala command failed after ${MAX_RETRIES} attempts."

exit "${COMMAND_STATUS}"

