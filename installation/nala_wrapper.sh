#!/bin/sh
#: Name:        nala_wrapper.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (nala_wrapper.sh) with cross-tier flat .deb S3 pool.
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
while "${FUSER:-/usr/bin/fuser}" /var/lib/dpkg/lock-frontend >/dev/null 2>&1
do
        "${ECHO:-echo}" "Waiting for another package manager process to complete..."
        "${SLEEP:-sleep}" 5
done

CACHE_BUCKET_TYPE="software-cache"
APT_ARCHIVES="/var/cache/apt/archives"
APT_LISTS="/var/lib/apt/lists"
TMP_CACHE="/tmp/nala-pool-$$"
IS_INSTALL=0
LISTS_RESTORED=0

DS_OPS="${HOME}/services/datastore/operations"
[ ! -d "${DS_OPS}" ] && DS_OPS="${HOME}/providerscripts/datastore"

if [ "${1}" = "install" ] && [ -x "${DS_OPS}/MountDatastore.sh" ]
then
        IS_INSTALL=1
        OS_CODENAME="$("${AWK:-/usr/bin/awk}" -F= '/^VERSION_CODENAME=/{print $2}' /etc/os-release 2>/dev/null || "${ECHO:-echo}" "linux")"
        OS_ARCH="$("${DPKG:-/usr/bin/dpkg}" --print-architecture 2>/dev/null || "${ECHO:-echo}" "amd64")"
        LISTS_ARCHIVE="${OS_CODENAME}-${OS_ARCH}-apt-lists.tar.gz"
        DEB_SUBDIR="debs/${OS_CODENAME}-${OS_ARCH}"

        "${MKDIR:-/bin/mkdir}" -p "${TMP_CACHE}/lists" "${TMP_CACHE}/debs"
        "${DS_OPS}/MountDatastore.sh" "${CACHE_BUCKET_TYPE}" "distributed" >/dev/null 2>&1 || true

        # 1. Sync shared apt/lists index so all nodes resolve identical .deb versions
        if [ "${REFRESH_CACHE}" -eq 1 ]
        then
                "${ECHO:-echo}" "INFO: Forced refresh requested. Updating apt lists..."
                DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" update
        elif "${DS_OPS}/GetFromDatastore.sh" "${CACHE_BUCKET_TYPE}" "${LISTS_ARCHIVE}" "${TMP_CACHE}" >/dev/null 2>&1 && [ -f "${TMP_CACHE}/${LISTS_ARCHIVE}" ]
        then
                if "${TAR:-/bin/tar}" -xzf "${TMP_CACHE}/${LISTS_ARCHIVE}" -C "${TMP_CACHE}" 2>/dev/null
                then
                        NOW_EPOCH="$("${DATE:-/bin/date}" +%s)"
                        CREATED_EPOCH="$(cat "${TMP_CACHE}/created_at" 2>/dev/null || "${ECHO:-echo}" 0)"
                        CACHE_AGE=$((NOW_EPOCH - CREATED_EPOCH))

                        if [ "${CACHE_TTL_DAYS}" -gt 0 ] && [ "${CACHE_AGE}" -gt "${CACHE_TTL_SECONDS}" ]
                        then
                                "${ECHO:-echo}" "INFO: Shared apt lists expired. Refreshing from upstream..."
                                DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" update
                        else
                                "${ECHO:-echo}" "INFO: Restoring shared apt lists from S3 pool..."
                                "${FIND:-/usr/bin/find}" "${APT_LISTS}" -maxdepth 1 -type f -delete 2>/dev/null || true
                                "${CP:-/bin/cp}" -rf "${TMP_CACHE}/lists/"* "${APT_LISTS}/" 2>/dev/null || true
                                LISTS_RESTORED=1
                        fi
                fi
        else
                "${ECHO:-echo}" "INFO: No shared apt lists in S3 yet. Running nala update..."
                DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" update
        fi
fi
NEEDED_DEBS=""
PRE_EXISTING_DEBS=""

if [ "${IS_INSTALL}" -eq 1 ]
then
        # Ask apt-get for the exact .deb filenames needed for this node's packages
        # Strip 'install' ($1) and pass remaining args to --print-uris
        shift
        URI_OUTPUT="$("${APT_GET:-/usr/bin/apt-get}" install --print-uris -y "$@" 2>/dev/null || true)"
        set -- "install" "$@"

        NEEDED_DEBS="$(printf "%s\n" "${URI_OUTPUT}" | "${AWK:-/usr/bin/awk}" "/^'/ { print \$2 }")"
        HIT_COUNT=0
        MISS_COUNT=0

        for deb_file in ${NEEDED_DEBS}
        do
                if [ -f "${APT_ARCHIVES}/${deb_file}" ]
                then
                        PRE_EXISTING_DEBS="${PRE_EXISTING_DEBS} ${deb_file}"
                        HIT_COUNT=$((HIT_COUNT + 1))
                elif [ "${REFRESH_CACHE}" -eq 0 ] && "${DS_OPS}/GetFromDatastore.sh" "${CACHE_BUCKET_TYPE}" "${DEB_SUBDIR}/${deb_file}" "${APT_ARCHIVES}" >/dev/null 2>&1 && [ -f "${APT_ARCHIVES}/${deb_file}" ]
                then
                        PRE_EXISTING_DEBS="${PRE_EXISTING_DEBS} ${deb_file}"
                        HIT_COUNT=$((HIT_COUNT + 1))
                else
                        MISS_COUNT=$((MISS_COUNT + 1))
                fi
        done

        "${ECHO:-echo}" "INFO: S3 Flat .deb Pool -> HIT: ${HIT_COUNT} | MISS: ${MISS_COUNT}"
fi
MAX_RETRIES=5
RETRY_COUNT=0
COMMAND_STATUS=0

if [ "${IS_INSTALL}" -eq 1 ]
then
        printf 'APT::Keep-Downloaded-Packages "true";\n' > /etc/apt/apt.conf.d/99adt-keep-debs
fi

is_pre_existing() {
        target="$1"
        for existing in ${PRE_EXISTING_DEBS}
        do
                [ "${target}" = "${existing}" ] && return 0
        done
        return 1
}

while [ "${RETRY_COUNT}" -lt "${MAX_RETRIES}" ]
do
        RETRY_COUNT=$((RETRY_COUNT + 1))
        NALA_CMD_STATUS=0

        DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" "$@" || NALA_CMD_STATUS=$?

        if [ "${NALA_CMD_STATUS}" -eq 0 ]
        then
                if [ "${IS_INSTALL}" -eq 1 ]
                then
                        # Upload shared apt-lists snapshot if we refreshed or didn't restore from S3
                        if [ "${LISTS_RESTORED}" -eq 0 ]
                        then
                                "${ECHO:-echo}" "INFO: Uploading shared apt lists (${LISTS_ARCHIVE}) to S3..."
                                "${RM:-/bin/rm}" -rf "${TMP_CACHE}/lists"
                                "${MKDIR:-/bin/mkdir}" -p "${TMP_CACHE}/lists"
                                "${DATE:-/bin/date}" +%s > "${TMP_CACHE}/created_at"
                                "${CP:-/bin/cp}" -rf "${APT_LISTS}/"* "${TMP_CACHE}/lists/" 2>/dev/null || true
                                "${RM:-/bin/rm}" -rf "${TMP_CACHE}/lists/partial" "${TMP_CACHE}/lists/lock"
                                "${TAR:-/bin/tar}" -czf "${TMP_CACHE}/${LISTS_ARCHIVE}" -C "${TMP_CACHE}" created_at lists
                                "${DS_OPS}/PutToDatastore.sh" "${CACHE_BUCKET_TYPE}" "${TMP_CACHE}/${LISTS_ARCHIVE}" "root" "distributed" "yes" >/dev/null 2>&1 || true
                        fi

                        # Upload ONLY the newly downloaded .deb files that were not already in S3
                        for deb_path in "${APT_ARCHIVES}"/*.deb
                        do
                                [ -e "${deb_path}" ] || continue
                                deb_name="$("${BASENAME:-/usr/bin/basename}" "${deb_path}")"
                                if ! is_pre_existing "${deb_name}"
                                then
                                        "${ECHO:-echo}" "INFO: Uploading new .deb to pool: ${DEB_SUBDIR}/${deb_name}"
                                        "${DS_OPS}/PutToDatastore.sh" "${CACHE_BUCKET_TYPE}" "${deb_path}" "${DEB_SUBDIR}" "distributed" "no" >/dev/null 2>&1 || true
                                fi
                        done

                        "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                fi

                "${RM:-/bin/rm}" -f /etc/apt/apt.conf.d/99adt-keep-debs
                "${RM:-/bin/rm}" -rf "${TMP_CACHE}"
                "${ECHO:-echo}" "SUCCESS: Nala command completed successfully."
                exit 0
        else
                COMMAND_STATUS="${NALA_CMD_STATUS}"
                "${ECHO:-echo}" "WARNING: Nala command failed (attempt ${RETRY_COUNT}/${MAX_RETRIES}, exit code: ${COMMAND_STATUS})."

                if [ "${IS_INSTALL}" -eq 1 ] && [ "${LISTS_RESTORED}" -eq 1 ]
                then
                        "${ECHO:-echo}" "INFO: Restored apt lists may be stale. Refreshing from upstream..."
                        LISTS_RESTORED=0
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
