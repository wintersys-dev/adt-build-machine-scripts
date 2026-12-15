#!/bin/sh
#: Name:        nala_wrapper.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (nala_wrapper.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       nala_wrapper.sh [--refresh-cache] [--cache-ttl <days>] [options]
#:              nala_wrapper.sh [-h|--help]
###################################################################################
set -e

if [ -r /home/homedir.dat ]
then
        HOME="$(cat /home/homedir.dat)"
        [ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"
elif [ -r /home/buildhome.dat ]
then
        HOME="$(cat /home/buildhome.dat)"
        [ -r "${HOME}/helpers/services/Environment.sh" ] && . "${HOME}/helpers/services/Environment.sh"
fi

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
        "${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
        exit 0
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

# --- S3 Cross-Machine Read-Through Cache Setup ---
CACHE_BUCKET_TYPE="software-cache"
CACHE_SUBDIR="pkg-cache"
APT_ARCHIVES="/var/cache/apt/archives"
APT_LISTS="/var/lib/apt/lists"
TMP_CACHE="/tmp/nala-cache-$$"
CACHE_HIT=0
IS_INSTALL=0

DS_OPS="${HOME}/services/datastore/operations"
[ ! -d "${DS_OPS}" ] && DS_OPS="${HOME}/providerscripts/datastore"

has_apt_lists() {
        for f in "${APT_LISTS}"/*_Packages "${APT_LISTS}"/*_Packages.lz4 "${APT_LISTS}"/*_Packages.gz
        do
                [ -e "${f}" ] && return 0
        done
        return 1
}

has_deb_files() {
        for f in "${APT_ARCHIVES}"/*.deb
        do
                [ -e "${f}" ] && return 0
        done
        return 1
}
if [ "${1}" = "install" ] && [ -x "${DS_OPS}/MountDatastore.sh" ]
then
        IS_INSTALL=1
        OS_CODENAME="$("${AWK:-/usr/bin/awk}" -F= '/^VERSION_CODENAME=/{print $2}' /etc/os-release 2>/dev/null || "${ECHO:-echo}" "linux")"
        OS_ARCH="$("${DPKG:-/usr/bin/dpkg}" --print-architecture 2>/dev/null || "${ECHO:-echo}" "amd64")"
        CACHE_KEY="$(printf "%s:%s:%s" "${OS_CODENAME}" "${OS_ARCH}" "$*" | "${SHA256SUM:-/usr/bin/sha256sum}" | "${AWK:-/usr/bin/awk}" '{print $1}')"
        CACHE_FILE="${OS_CODENAME}-${OS_ARCH}-${CACHE_KEY}.tar.gz"
        REMOTE_OBJECT="${CACHE_SUBDIR}/${CACHE_FILE}"

        "${MKDIR:-/bin/mkdir}" -p "${TMP_CACHE}/archives" "${TMP_CACHE}/lists"
        "${DS_OPS}/MountDatastore.sh" "${CACHE_BUCKET_TYPE}" "distributed" >/dev/null 2>&1 || true

        if [ "${REFRESH_CACHE}" -eq 1 ]
        then
                "${ECHO:-echo}" "INFO: Forced cache refresh (${REMOTE_OBJECT}). Updating package lists..."
                "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" update
        elif "${DS_OPS}/GetFromDatastore.sh" "${CACHE_BUCKET_TYPE}" "${REMOTE_OBJECT}" "${TMP_CACHE}" >/dev/null 2>&1 && [ -f "${TMP_CACHE}/${CACHE_FILE}" ]
        then
                if "${TAR:-/bin/tar}" -xzf "${TMP_CACHE}/${CACHE_FILE}" -C "${TMP_CACHE}" 2>/dev/null
                then
                        NOW_EPOCH="$("${DATE:-/bin/date}" +%s)"
                        CREATED_EPOCH="$(cat "${TMP_CACHE}/created_at" 2>/dev/null || "${ECHO:-echo}" 0)"
                        CACHE_AGE=$((NOW_EPOCH - CREATED_EPOCH))

                        if [ "${CACHE_TTL_DAYS}" -gt 0 ] && [ "${CACHE_AGE}" -gt "${CACHE_TTL_SECONDS}" ]
                        then
                                "${ECHO:-echo}" "INFO: S3 cache EXPIRED (${REMOTE_OBJECT}). Refreshing from upstream..."
                                "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                                DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" update
                        else
                                "${ECHO:-echo}" "INFO: S3 cache HIT (${REMOTE_OBJECT}). Restoring archives and apt lists..."
                                "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                                "${CP:-/bin/cp}" -f "${TMP_CACHE}/archives/"*.deb "${APT_ARCHIVES}/" 2>/dev/null || true
                                "${FIND:-/usr/bin/find}" "${APT_LISTS}" -maxdepth 1 -type f -delete 2>/dev/null || true
                                "${CP:-/bin/cp}" -rf "${TMP_CACHE}/lists/"* "${APT_LISTS}/" 2>/dev/null || true
                                CACHE_HIT=1
                        fi
                else
                        "${ECHO:-echo}" "WARN: Corrupt cache archive (${REMOTE_OBJECT}). Falling back to upstream..."
                        "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                fi
        else
                "${ECHO:-echo}" "INFO: S3 cache MISS (${REMOTE_OBJECT}). Cleaning local archives..."
                "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                if ! has_apt_lists
                then
                        "${ECHO:-echo}" "INFO: Empty apt lists detected. Running nala update..."
                        DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" update
                fi
        fi
fi

MAX_RETRIES=5
RETRY_COUNT=0
COMMAND_STATUS=0

# Ensure apt/nala always retains downloaded .deb files during install
if [ "${IS_INSTALL}" -eq 1 ]
then
        printf 'APT::Keep-Downloaded-Packages "true";\n' > /etc/apt/apt.conf.d/99adt-keep-debs
fi

while [ "${RETRY_COUNT}" -lt "${MAX_RETRIES}" ]
do
        RETRY_COUNT=$((RETRY_COUNT + 1))
        NALA_CMD_STATUS=0

        DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" "$@" || NALA_CMD_STATUS=$?

        if [ "${NALA_CMD_STATUS}" -eq 0 ]
        then
                if [ "${IS_INSTALL}" -eq 1 ] && [ "${CACHE_HIT}" -eq 0 ]
                then
                        if has_deb_files
                        then
                                "${ECHO:-echo}" "INFO: Uploading .deb archives and apt lists (${CACHE_FILE}) to S3 cache..."
                                "${RM:-/bin/rm}" -rf "${TMP_CACHE}/archives" "${TMP_CACHE}/lists"
                                "${MKDIR:-/bin/mkdir}" -p "${TMP_CACHE}/archives" "${TMP_CACHE}/lists"
                                "${DATE:-/bin/date}" +%s > "${TMP_CACHE}/created_at"
                                "${CP:-/bin/cp}" -f "${APT_ARCHIVES}/"*.deb "${TMP_CACHE}/archives/"
                                "${CP:-/bin/cp}" -rf "${APT_LISTS}/"* "${TMP_CACHE}/lists/" 2>/dev/null || true
                                "${RM:-/bin/rm}" -rf "${TMP_CACHE}/lists/partial" "${TMP_CACHE}/lists/lock"
                                "${TAR:-/bin/tar}" -czf "${TMP_CACHE}/${CACHE_FILE}" -C "${TMP_CACHE}" created_at archives lists

                                if ! "${DS_OPS}/PutToDatastore.sh" "${CACHE_BUCKET_TYPE}" "${TMP_CACHE}/${CACHE_FILE}" "root" "distributed" "yes"
                                then
                                        "${ECHO:-echo}" "WARN: PutToDatastore.sh failed for ${CACHE_FILE}."
                                fi
                                "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                        else
                                "${ECHO:-echo}" "INFO: No new .deb files in ${APT_ARCHIVES} (packages likely already installed); skipping cache upload."
                        fi
                fi

                "${RM:-/bin/rm}" -f /etc/apt/apt.conf.d/99adt-keep-debs
                "${RM:-/bin/rm}" -rf "${TMP_CACHE}"
                "${ECHO:-echo}" "SUCCESS: Nala command completed successfully."
                exit 0
        else
                COMMAND_STATUS="${NALA_CMD_STATUS}"
                "${ECHO:-echo}" "WARNING: Nala command failed (attempt ${RETRY_COUNT}/${MAX_RETRIES}, exit code: ${COMMAND_STATUS})."

                if [ "${IS_INSTALL}" -eq 1 ] && [ "${CACHE_HIT}" -eq 1 ]
                then
                        "${ECHO:-echo}" "INFO: Invalidating stale cache hit and refreshing package lists..."
                        CACHE_HIT=0
                        DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" update || true
                fi

                if [ "${RETRY_COUNT}" -lt "${MAX_RETRIES}" ]
                then
                        "${ECHO:-echo}" "Retrying in 5 seconds..."
                        "${SLEEP:-sleep}" 5
                fi
        fi
done

"${RM:-/bin/rm}" -f /etc/apt/apt.conf.d/99adt-keep-debs
"${RM:-/bin/rm}" -rf "${TMP_CACHE}"
"${ECHO:-echo}" "ERROR: Nala command failed after ${MAX_RETRIES} attempts."

exit "${COMMAND_STATUS}"




