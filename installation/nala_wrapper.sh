#!/bin/sh
#: Name:        nala_wrapper.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (nala_wrapper.sh) with single upfront all-debs S3 bundle.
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
TMP_CACHE="${HOME}/runtime/tmp/nala-all-debs-$$"
IS_INSTALL=0
BUNDLE_RESTORED=0
PRE_EXISTING_DEBS=""

trap '"${RM:-/bin/rm}" -rf "${TMP_CACHE}" /etc/apt/apt.conf.d/99adt-keep-debs' EXIT

DS_OPS="${HOME}/services/datastore/operations"
[ ! -d "${DS_OPS}" ] && DS_OPS="${HOME}/providerscripts/datastore"

if [ "${1}" = "install" ] && [ -x "${DS_OPS}/MountDatastore.sh" ]
then
        IS_INSTALL=1
        OS_CODENAME="$("${AWK:-/usr/bin/awk}" -F= '/^VERSION_CODENAME=/{print $2}' /etc/os-release 2>/dev/null || "${ECHO:-echo}" "linux")"
        OS_ARCH="$("${DPKG:-/usr/bin/dpkg}" --print-architecture 2>/dev/null || "${ECHO:-echo}" "amd64")"
        BUNDLE_FILE="${OS_CODENAME}-${OS_ARCH}-all-debs.tar.gz"

        for arg in "$@"
        do
                if [ "${arg}" = "ufw" ]
                then
                        if "${DPKG:-/usr/bin/dpkg}" -s netfilter-persistent >/dev/null 2>&1 || "${DPKG:-/usr/bin/dpkg}" -s iptables-persistent >/dev/null 2>&1
                        then
                                "${ECHO:-echo}" "INFO: Removing conflicting netfilter-persistent/iptables-persistent before installing ufw..."
                                DEBIAN_FRONTEND=noninteractive "${APT_GET:-/usr/bin/apt-get}" purge -y netfilter-persistent iptables-persistent >/dev/null 2>&1 || true
                        fi
                        break
                fi
        done

        "${MKDIR:-/bin/mkdir}" -p "${TMP_CACHE}/archives" "${TMP_CACHE}/lists"
        "${DS_OPS}/MountDatastore.sh" "${CACHE_BUCKET_TYPE}" "distributed" >/dev/null 2>&1 || true

        if [ "${REFRESH_CACHE}" -eq 1 ]
        then
                "${ECHO:-echo}" "INFO: Forced refresh requested (${BUNDLE_FILE}). Updating apt lists..."
                "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" update
        elif "${DS_OPS}/GetFromDatastore.sh" "${CACHE_BUCKET_TYPE}" "${BUNDLE_FILE}" "${TMP_CACHE}" >/dev/null 2>&1 && [ -f "${TMP_CACHE}/${BUNDLE_FILE}" ]
        then
                if "${TAR:-/bin/tar}" -xzf "${TMP_CACHE}/${BUNDLE_FILE}" -C "${TMP_CACHE}" 2>/dev/null
                then
                        NOW_EPOCH="$("${DATE:-/bin/date}" +%s)"
                        CREATED_EPOCH="$(cat "${TMP_CACHE}/created_at" 2>/dev/null || "${ECHO:-echo}" 0)"
                        CACHE_AGE=$((NOW_EPOCH - CREATED_EPOCH))

                        if [ "${CACHE_TTL_DAYS}" -gt 0 ] && [ "${CACHE_AGE}" -gt "${CACHE_TTL_SECONDS}" ]
                        then
                                "${ECHO:-echo}" "INFO: S3 bundle EXPIRED (${BUNDLE_FILE}, age: $((CACHE_AGE / 86400))d > ${CACHE_TTL_DAYS}d). Refreshing..."
                                "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                                DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" update
                        else
                                "${ECHO:-echo}" "INFO: S3 bundle HIT (${BUNDLE_FILE}). Restoring all cached .deb archives and apt lists upfront..."
                                "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                                "${FIND:-/usr/bin/find}" "${APT_LISTS}" -maxdepth 1 -type f -delete 2>/dev/null || true
                                "${TAR:-/bin/tar}" -xzf "${TMP_CACHE}/${BUNDLE_FILE}" -C "${APT_ARCHIVES}" --strip-components=1 archives 2>/dev/null || true
                                "${TAR:-/bin/tar}" -xzf "${TMP_CACHE}/${BUNDLE_FILE}" -C "${APT_LISTS}" --strip-components=1 lists 2>/dev/null || true


                                for f in "${APT_ARCHIVES}"/*.deb
                                do
                                        [ -e "${f}" ] && PRE_EXISTING_DEBS="${PRE_EXISTING_DEBS} $("${BASENAME:-/usr/bin/basename}" "${f}")"
                                done
                                BUNDLE_RESTORED=1
                        fi
                else
                        "${ECHO:-echo}" "WARN: Corrupt bundle (${BUNDLE_FILE}). Refreshing from upstream..."
                        "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                        DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" update
                fi
        else
                "${ECHO:-echo}" "INFO: S3 bundle MISS (${BUNDLE_FILE}). Running nala update..."
                "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" update
        fi
fi
MAX_RETRIES=5
RETRY_COUNT=0
COMMAND_STATUS=0

if [ "${IS_INSTALL}" -eq 1 ]
then
        printf 'APT::Keep-Downloaded-Packages "true";\n' > /etc/apt/apt.conf.d/99adt-keep-debs
        "${ECHO:-echo}" "man-db man-db/auto-update boolean false" | "${DEBCONF_SET_SELECTIONS:-/usr/bin/debconf-set-selections}" 2>/dev/null || true
fi

has_any_debs() {
        for f in "${APT_ARCHIVES}"/*.deb
        do
                [ -e "${f}" ] && return 0
        done
        return 1
}

has_new_debs() {
        for deb_path in "${APT_ARCHIVES}"/*.deb
        do
                [ -e "${deb_path}" ] || continue
                deb_name="$("${BASENAME:-/usr/bin/basename}" "${deb_path}")"
                found=0
                for existing in ${PRE_EXISTING_DEBS}
                do
                        if [ "${deb_name}" = "${existing}" ]
                        then
                                found=1
                                break
                        fi
                done
                [ "${found}" -eq 0 ] && return 0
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
                if [ "${IS_INSTALL}" -eq 1 ] && has_any_debs && { [ "${BUNDLE_RESTORED}" -eq 0 ] || has_new_debs; }
                then
                        "${ECHO:-echo}" "INFO: Packaging and uploading ${BUNDLE_FILE} to S3..."
                        "${RM:-/bin/rm}" -rf "${TMP_CACHE}/archives" "${TMP_CACHE}/lists" "${TMP_CACHE}/${BUNDLE_FILE}"
                        "${MKDIR:-/bin/mkdir}" -p "${TMP_CACHE}/archives" "${TMP_CACHE}/lists"
                        "${DATE:-/bin/date}" +%s > "${TMP_CACHE}/created_at"
                        "${CP:-/bin/cp}" -f "${APT_ARCHIVES}/"*.deb "${TMP_CACHE}/archives/"
                        "${CP:-/bin/cp}" -rf "${APT_LISTS}/"* "${TMP_CACHE}/lists/" 2>/dev/null || true
                        "${RM:-/bin/rm}" -rf "${TMP_CACHE}/lists/partial" "${TMP_CACHE}/lists/lock"
                        "${TAR:-/bin/tar}" -czf "${TMP_CACHE}/${BUNDLE_FILE}" -C "${TMP_CACHE}" created_at archives lists

                        if ! "${DS_OPS}/PutToDatastore.sh" "${CACHE_BUCKET_TYPE}" "${TMP_CACHE}/${BUNDLE_FILE}" "root" "distributed" "yes"
                        then
                                "${ECHO:-echo}" "WARN: PutToDatastore.sh failed to upload ${BUNDLE_FILE}."
                        fi
                elif [ "${IS_INSTALL}" -eq 1 ]
                then
                        "${ECHO:-echo}" "INFO: No new .deb files downloaded (BUNDLE_RESTORED=${BUNDLE_RESTORED}); skipping S3 upload."
                fi

                "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                "${ECHO:-echo}" "SUCCESS: Nala command completed successfully."
                exit 0
        else
                COMMAND_STATUS="${NALA_CMD_STATUS}"
                "${ECHO:-echo}" "WARNING: Nala command failed (attempt ${RETRY_COUNT}/${MAX_RETRIES}, exit code: ${COMMAND_STATUS})."

                if [ "${IS_INSTALL}" -eq 1 ] && [ "${BUNDLE_RESTORED}" -eq 1 ]
                then
                        "${ECHO:-echo}" "INFO: Restored bundle may be stale. Refreshing from upstream..."
                        BUNDLE_RESTORED=0
                        PRE_EXISTING_DEBS=""
                        "${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
                        DEBIAN_FRONTEND=noninteractive "${NALA:-/usr/bin/nala}" update || true
                fi

                if [ "${RETRY_COUNT}" -lt "${MAX_RETRIES}" ]
                then
                        "${ECHO:-echo}" "Retrying in 5 seconds..."
                        "${SLEEP:-sleep}" 5
                fi
        fi
done

"${RM:-/bin/rm}" -f "${APT_ARCHIVES}"/*.deb
"${ECHO:-echo}" "ERROR: Nala command failed after ${MAX_RETRIES} attempts."

exit "${COMMAND_STATUS}"
