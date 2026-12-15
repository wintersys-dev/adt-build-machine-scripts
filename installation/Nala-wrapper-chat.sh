
#!/bin/bash
set -e

#:
#: Nala wrapper with distributed package caching.
#: Supports:
#:   --refresh-cache       Force an upstream package-list refresh.
#:   --cache-ttl DAYS      Set distributed cache lifetime (default: 7).
#:   -h, --help            Display this help.
#:

# ---------------------------------------------------------------------------
# Environment
# ---------------------------------------------------------------------------

if [ -r /home/homedir.dat ]
then
    HOME="$(cat /home/homedir.dat)"
elif [ -r /home/buildhome.dat ]
then
    HOME="$(cat /home/buildhome.dat)"
fi

if [ -z "${HOME:-}" ] || [ ! -d "${HOME}" ]
then
    echo "ERROR: Unable to determine a valid HOME directory." >&2
    exit 1
fi

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]
then
    "${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
    exit 0
fi

case "${NALA_WRAPPER_DEBUG:-0}" in
    1|true|yes)
        set -x
        ;;
esac

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------

REFRESH_CACHE="${REFRESH_PKG_CACHE:-0}"
CACHE_TTL_DAYS="${PKG_CACHE_TTL_DAYS:-7}"

MAX_RETRIES=5
RETRY_COUNT=0
COMMAND_STATUS=0

CACHE_BUCKET_TYPE="software-cache"

APT_ARCHIVES="/var/cache/apt/archives"
APT_LISTS="/var/lib/apt/lists"

LOCK_DIR="/run/lock"
WRAPPER_LOCK="${LOCK_DIR}/nala-distributed-wrapper.lock"

TMP_CACHE="${HOME}/runtime/tmp/nala-all-debs-$$"
APT_CONFIG="/etc/apt/apt.conf.d/99adt-keep-debs-$$"

IS_INSTALL=0
BUNDLE_RESTORED=0
CREATED_APT_CONFIG=0
LOCK_ACQUIRED=0

# ---------------------------------------------------------------------------
# Argument processing
# ---------------------------------------------------------------------------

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

    elif [ "${ARG}" = "--cache-ttl" ]
    then
        if [ "${I}" -ge "${ARG_COUNT}" ]
        then
            echo "ERROR: --cache-ttl requires a value." >&2
            exit 2
        fi

        CACHE_TTL_DAYS="$1"
        shift
        I=$((I + 1))

    else
        set -- "$@" "${ARG}"
    fi
done

case "${REFRESH_CACHE}" in
    0|1)
        ;;
    *)
        echo "ERROR: REFRESH_PKG_CACHE must be 0 or 1." >&2
        exit 2
        ;;
esac

case "${CACHE_TTL_DAYS}" in
    ''|*[!0-9]*)
        echo "ERROR: Invalid cache TTL: ${CACHE_TTL_DAYS}" >&2
        exit 2
        ;;
esac

CACHE_TTL_SECONDS=$((CACHE_TTL_DAYS * 86400))

# ---------------------------------------------------------------------------
# Cleanup
# ---------------------------------------------------------------------------

cleanup() {
    if [ "${CREATED_APT_CONFIG}" -eq 1 ]
    then
        "${RM:-/bin/rm}" -f "${APT_CONFIG}"
    fi

    "${RM:-/bin/rm}" -rf "${TMP_CACHE}"

    if [ "${LOCK_ACQUIRED}" -eq 1 ]
    then
        "${RM:-/bin/rmdir}" "${WRAPPER_LOCK}" 2>/dev/null || true
    fi
}

trap cleanup EXIT
trap 'exit 1' HUP INT TERM

"${MKDIR:-/bin/mkdir}" -p "${LOCK_DIR}" "${HOME}/runtime/tmp"

# ---------------------------------------------------------------------------
# Wrapper-level concurrency protection
# ---------------------------------------------------------------------------

if ! "${MKDIR:-/bin/mkdir}" "${WRAPPER_LOCK}" 2>/dev/null
then
    echo "Waiting for another Nala wrapper instance..."

    while [ -d "${WRAPPER_LOCK}" ]
    do
        "${SLEEP:-sleep}" 5
    done

    if ! "${MKDIR:-/bin/mkdir}" "${WRAPPER_LOCK}" 2>/dev/null
    then
        echo "ERROR: Unable to acquire Nala wrapper lock." >&2
        exit 1
    fi
fi

LOCK_ACQUIRED=1

# ---------------------------------------------------------------------------
# Package manager lock detection
# ---------------------------------------------------------------------------

wait_for_package_manager() {
    while
        "${FUSER:-/usr/bin/fuser}" \
            /var/lib/dpkg/lock-frontend \
            /var/lib/dpkg/lock \
            /var/lib/apt/lists/lock \
            /var/cache/apt/archives/lock \
            >/dev/null 2>&1
    do
        echo "Waiting for another package manager process to complete..."
        "${SLEEP:-sleep}" 5
    done
}

wait_for_package_manager

# ---------------------------------------------------------------------------
# Datastore configuration
# ---------------------------------------------------------------------------

DS_OPS="${HOME}/services/datastore/operations"

if [ ! -d "${DS_OPS}" ]
then
    DS_OPS="${HOME}/providerscripts/datastore"
fi

# ---------------------------------------------------------------------------
# Install-specific preparation
# ---------------------------------------------------------------------------

if [ "${1:-}" = "install" ] && [ -x "${DS_OPS}/MountDatastore.sh" ]
then
    IS_INSTALL=1

    OS_CODENAME="$(
        "${AWK:-/usr/bin/awk}" -F= \
            '/^VERSION_CODENAME=/{print $2}' \
            /etc/os-release 2>/dev/null || true
    )"

    OS_ARCH="$(
        "${DPKG:-/usr/bin/dpkg}" --print-architecture 2>/dev/null || true
    )"

    OS_CODENAME="${OS_CODENAME:-linux}"
    OS_ARCH="${OS_ARCH:-amd64}"

    BUNDLE_FILE="${OS_CODENAME}-${OS_ARCH}-all-debs.tar.gz"

    # Handle UFW conflicts.
    for arg in "$@"
    do
        if [ "${arg}" = "ufw" ]
        then
            if "${DPKG:-/usr/bin/dpkg}" -s netfilter-persistent >/dev/null 2>&1 ||
               "${DPKG:-/usr/bin/dpkg}" -s iptables-persistent >/dev/null 2>&1
            then
                echo "INFO: Removing conflicting netfilter-persistent packages..."

                DEBIAN_FRONTEND=noninteractive \
                    "${APT_GET:-/usr/bin/apt-get}" \
                    purge -y netfilter-persistent iptables-persistent \
                    >/dev/null 2>&1 || true
            fi

            break
        fi
    done

    "${MKDIR:-/bin/mkdir}" -p \
        "${TMP_CACHE}/archives" \
        "${TMP_CACHE}/lists" \
        "${TMP_CACHE}/restore"

    # Mount distributed datastore.
    "${DS_OPS}/MountDatastore.sh" \
        "${CACHE_BUCKET_TYPE}" distributed >/dev/null 2>&1 || true

    wait_for_package_manager

    # -----------------------------------------------------------------------
    # Cache refresh / retrieval
    # -----------------------------------------------------------------------

    if [ "${REFRESH_CACHE}" -eq 1 ]
    then
        echo "INFO: Forced refresh requested (${BUNDLE_FILE})."

        DEBIAN_FRONTEND=noninteractive \
            "${NALA:-/usr/bin/nala}" update

    elif "${DS_OPS}/GetFromDatastore.sh" \
        "${CACHE_BUCKET_TYPE}" "${BUNDLE_FILE}" "${TMP_CACHE}" \
        >/dev/null 2>&1 &&
        [ -f "${TMP_CACHE}/${BUNDLE_FILE}" ]
    then
        echo "INFO: Distributed cache bundle found (${BUNDLE_FILE})."

        if ! "${TAR:-/bin/tar}" -tzf \
            "${TMP_CACHE}/${BUNDLE_FILE}" >/dev/null 2>&1
        then
            echo "WARN: Corrupt cache bundle. Refreshing upstream."

            DEBIAN_FRONTEND=noninteractive \
                "${NALA:-/usr/bin/nala}" update

        elif ! "${TAR:-/bin/tar}" -tzf \
            "${TMP_CACHE}/${BUNDLE_FILE}" |
            "${AWK:-/usr/bin/awk}" '
                /^\// { bad=1 }
                /(^|\/)\.\.(\/|$)/ { bad=1 }
                !(
                    $0 == "created_at" ||
                    $0 ~ /^archives\// ||
                    $0 ~ /^lists\//
                ) { bad=1 }
                END { exit bad }
            '
        then
            echo "WARN: Invalid cache bundle contents. Refreshing upstream."

            DEBIAN_FRONTEND=noninteractive \
                "${NALA:-/usr/bin/nala}" update

        elif "${TAR:-/bin/tar}" \
            -xzf "${TMP_CACHE}/${BUNDLE_FILE}" \
            -C "${TMP_CACHE}/restore" \
            --no-same-owner \
            --no-same-permissions 2>/dev/null
        then
            NOW_EPOCH="$("${DATE:-/bin/date}" +%s)"

            CREATED_EPOCH="$(
                cat "${TMP_CACHE}/restore/created_at" 2>/dev/null || true
            )"

            case "${CREATED_EPOCH}" in
                ''|*[!0-9]*)
                    CREATED_EPOCH=0
                    ;;
            esac

            CACHE_AGE=$((NOW_EPOCH - CREATED_EPOCH))

            if [ "${CREATED_EPOCH}" -eq 0 ] ||
               [ "${CACHE_AGE}" -lt 0 ] ||
               {
                   [ "${CACHE_TTL_DAYS}" -gt 0 ] &&
                   [ "${CACHE_AGE}" -gt "${CACHE_TTL_SECONDS}" ]
               }
            then
                echo "INFO: Cache expired or invalid. Refreshing upstream."

                DEBIAN_FRONTEND=noninteractive \
                    "${NALA:-/usr/bin/nala}" update

            else
                echo "INFO: Cache HIT (${BUNDLE_FILE})."

                # Restore package archives without overwriting existing files.
                for f in "${TMP_CACHE}/restore/archives/"*.deb
                do
                    [ -f "${f}" ] || continue

                    DEST="${APT_ARCHIVES}/$("${BASENAME:-/usr/bin/basename}" "${f}")"

                    if [ ! -e "${DEST}" ]
                    then
                        "${CP:-/bin/cp}" -f "${f}" "${DEST}"
                    fi
                done

                # Restore package lists only when the local lists directory
                # has no existing regular files. Avoid mixing old and new
                # repository indexes.
                EXISTING_LISTS=0

                for f in "${APT_LISTS}"/*
                do
                    if [ -f "${f}" ]
                    then
                        EXISTING_LISTS=1
                        break
                    fi
                done

                if [ "${EXISTING_LISTS}" -eq 0 ] &&
                   [ -d "${TMP_CACHE}/restore/lists" ]
                then
                    "${CP:-/bin/cp}" -rf \
                        "${TMP_CACHE}/restore/lists/." \
                        "${APT_LISTS}/"
                fi

                BUNDLE_RESTORED=1
            fi

        else
            echo "WARN: Unable to extract cache bundle. Refreshing upstream."

            DEBIAN_FRONTEND=noninteractive \
                "${NALA:-/usr/bin/nala}" update
        fi

    else
        echo "INFO: Distributed cache MISS (${BUNDLE_FILE})."

        DEBIAN_FRONTEND=noninteractive \
            "${NALA:-/usr/bin/nala}" update
    fi
fi

# ---------------------------------------------------------------------------
# Preserve downloaded packages configuration
# ---------------------------------------------------------------------------

if [ "${IS_INSTALL}" -eq 1 ]
then
    printf 'APT::Keep-Downloaded-Packages "true";\n' > "${APT_CONFIG}"
    CREATED_APT_CONFIG=1

    "${ECHO:-echo}" \
        "man-db man-db/auto-update boolean false" |
        "${DEBCONF_SET_SELECTIONS:-/usr/bin/debconf-set-selections}" \
        2>/dev/null || true
fi

# ---------------------------------------------------------------------------
# Cache inspection
# ---------------------------------------------------------------------------

has_any_debs() {
    for f in "${APT_ARCHIVES}"/*.deb
    do
        [ -f "${f}" ] && return 0
    done

    return 1
}

has_new_debs() {
    for deb_path in "${APT_ARCHIVES}"/*.deb
    do
        [ -f "${deb_path}" ] || continue

        deb_name="$("${BASENAME:-/usr/bin/basename}" "${deb_path}")"
        found=0

        for existing in ${PRE_EXISTING_DEBS:-}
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

# Record pre-existing archives before invoking Nala.
PRE_EXISTING_DEBS=""

for f in "${APT_ARCHIVES}"/*.deb
do
    [ -f "${f}" ] || continue

    PRE_EXISTING_DEBS="${PRE_EXISTING_DEBS} $("${BASENAME:-/usr/bin/basename}" "${f}")"
done

# ---------------------------------------------------------------------------
# Nala execution and retry logic
# ---------------------------------------------------------------------------

while [ "${RETRY_COUNT}" -lt "${MAX_RETRIES}" ]
do
    RETRY_COUNT=$((RETRY_COUNT + 1))
    NALA_CMD_STATUS=0

    wait_for_package_manager

    DEBIAN_FRONTEND=noninteractive \
        "${NALA:-/usr/bin/nala}" "$@" || NALA_CMD_STATUS=$?

    if [ "${NALA_CMD_STATUS}" -eq 0 ]
    then
        # -------------------------------------------------------------------
        # Distributed cache packaging
        # -------------------------------------------------------------------

        if [ "${IS_INSTALL}" -eq 1 ] &&
           has_any_debs &&
           {
               [ "${BUNDLE_RESTORED}" -eq 0 ] ||
               has_new_debs
           }
        then
            echo "INFO: Packaging ${BUNDLE_FILE} for distributed storage."

            "${RM:-/bin/rm}" -rf \
                "${TMP_CACHE}/archives" \
                "${TMP_CACHE}/lists" \
                "${TMP_CACHE}/${BUNDLE_FILE}"

            "${MKDIR:-/bin/mkdir}" -p \
                "${TMP_CACHE}/archives" \
                "${TMP_CACHE}/lists"

            "${DATE:-/bin/date}" +%s \
                > "${TMP_CACHE}/created_at"

            # Package archives.
            for f in "${APT_ARCHIVES}"/*.deb
            do
                [ -f "${f}" ] || continue

                "${CP:-/bin/cp}" -f \
                    "${f}" "${TMP_CACHE}/archives/"
            done

            # APT repository lists.
            "${CP:-/bin/cp}" -rf \
                "${APT_LISTS}/." "${TMP_CACHE}/lists/" \
                2>/dev/null || true

            "${RM:-/bin/rm}" -rf \
                "${TMP_CACHE}/lists/partial" \
                "${TMP_CACHE}/lists/lock"

            # Build bundle.
            "${TAR:-/bin/tar}" \
                -czf "${TMP_CACHE}/${BUNDLE_FILE}" \
                -C "${TMP_CACHE}" \
                created_at archives lists

            # Upload bundle.
            if ! "${DS_OPS}/PutToDatastore.sh" \
                "${CACHE_BUCKET_TYPE}" \
                "${TMP_CACHE}/${BUNDLE_FILE}" \
                root distributed yes
            then
                echo "WARN: Failed to upload ${BUNDLE_FILE}."
            else
                echo "INFO: Distributed cache upload completed."
            fi

        elif [ "${IS_INSTALL}" -eq 1 ]
        then
            echo "INFO: No new .deb files downloaded. Skipping cache upload."
        fi

        echo "SUCCESS: Nala command completed successfully."

        exit 0

    else
        COMMAND_STATUS="${NALA_CMD_STATUS}"

        echo "WARNING: Nala command failed (attempt ${RETRY_COUNT}/${MAX_RETRIES}, exit code: ${COMMAND_STATUS})."

        # A restored cache may be stale or incomplete.
        if [ "${IS_INSTALL}" -eq 1 ] &&
           [ "${BUNDLE_RESTORED}" -eq 1 ]
        then
            echo "INFO: Cached bundle may be stale. Refreshing upstream."

            BUNDLE_RESTORED=0
            PRE_EXISTING_DEBS=""

            DEBIAN_FRONTEND=noninteractive \
                "${NALA:-/usr/bin/nala}" update || true
        fi

        if [ "${RETRY_COUNT}" -lt "${MAX_RETRIES}" ]
        then
            echo "Retrying in 5 seconds..."
            "${SLEEP:-sleep}" 5
        fi
    fi
done

echo "ERROR: Nala command failed after ${MAX_RETRIES} attempts."

exit "${COMMAND_STATUS}"
