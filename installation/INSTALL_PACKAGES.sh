#!/bin/sh
#: Name        : InstallPackages.sh
#: Description : Generic manifest-driven nala package installer with S3 datastore read-through cache.
#: Usage       : InstallPackages.sh [-m <manifest_file>] [-b <cache_bucket>] [--no-cache] [-h|--help]
#: Dependencies: /bin/sh, /usr/bin/nala, /usr/bin/apt-get, /usr/bin/sha256sum, /bin/tar, ADT datastore scripts
#: Exit Codes  : 0 = Success, 1 = Missing manifest or install failure
#set -x
set -e

APT_GET="/usr/bin/apt-get"
AWK="/usr/bin/awk"
CAT="/bin/cat"
DPKG="/usr/bin/dpkg"
GREP="/bin/grep"
MKDIR="/bin/mkdir"
NALA="/usr/bin/nala"
RM="/bin/rm"
SED="/bin/sed"
SHA256SUM="/usr/bin/sha256sum"
TAR="/bin/tar"
TR="/usr/bin/tr"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]; then
        ${GREP} '^#:' "$0" | ${SED} 's/^#: //'
        exit 0
fi

# Resolve BUILD_HOME
if [ -f "/home/buildhome.dat" ]; then
        BUILD_HOME="$(${CAT} /home/buildhome.dat | ${SED} 's/[[:space:]]*$//')"
else
        BUILD_HOME="$(cd "$(dirname "$0")/.." && pwd)"
fi

MANIFEST="${BUILD_HOME}/installation/packages.dat"
CACHE_BUCKET="software-cache"
USE_CACHE=1

while [ $# -gt 0 ]; do
        case "$1" in
                -m|--manifest)
                        MANIFEST="$2"
                        shift 2
                        ;;
                -b|--bucket)
                        CACHE_BUCKET="$2"
                        shift 2
                        ;;
                --no-cache)
                        USE_CACHE=0
                        shift 1
                        ;;
                *)
                        printf "ERROR: Unknown option '%s'\n" "$1" >&2
                        exit 1
                        ;;
        esac
done

if [ ! -f "${MANIFEST}" ]; then
        printf "ERROR: Manifest not found: %s\n" "${MANIFEST}" >&2
        exit 1
fi

# Datastore operation scripts
DS_OPS="${BUILD_HOME}/services/datastore/operations"
MOUNT_DS="${DS_OPS}/MountDatastore.sh"
GET_DS="${DS_OPS}/GetFromDatastore.sh"
PUT_DS="${DS_OPS}/PutToDatastore.sh"

# Parse clean package list
PACKAGES="$(${SED} 's/#.*//; s/^[[:space:]]*//; s/[[:space:]]*$//' "${MANIFEST}" | ${GREP} -v '^$' | ${TR} '\n' ' ')"
[ -z "${PACKAGES}" ] && exit 0

# Compute deterministic cache key from OS codename + sorted package list
OS_CODENAME="$(${AWK} -F= '/^VERSION_CODENAME=/{print $2}' /etc/os-release 2>/dev/null || printf "linux")"
PKG_HASH="$(printf "%s:%s" "${OS_CODENAME}" "${PACKAGES}" | ${SHA256SUM} | ${AWK} '{print $1}')"
CACHE_OBJECT="${OS_CODENAME}-${PKG_HASH}.tar.gz"
TMP_CACHE_DIR="/tmp/adt-pkg-cache-$$"
APT_ARCHIVE_DIR="/var/cache/apt/archives"

# Ensure dpkg/apt state is clean and bootstrap nala if missing
DEBIAN_FRONTEND=noninteractive ${DPKG} --configure -a
if [ ! -x "${NALA}" ]; then
        DEBIAN_FRONTEND=noninteractive ${APT_GET} update -qq
        DEBIAN_FRONTEND=noninteractive ${APT_GET} install -y -qq nala
fi

CACHE_HIT=0

# --- 1. Read-Through Cache Lookup ---
if [ "${USE_CACHE}" -eq 1 ] && [ -x "${MOUNT_DS}" ] && [ -x "${GET_DS}" ]; then
        ${MKDIR} -p "${TMP_CACHE_DIR}"
        "${MOUNT_DS}" "${CACHE_BUCKET}" "distributed" >/dev/null 2>&1 || true

    # Attempt to pull cached .deb archive bundle from local-region datastore
    if "${GET_DS}" "${CACHE_BUCKET}" "${CACHE_OBJECT}" "${TMP_CACHE_DIR}" "local" >/dev/null 2>&1 && [ -f "${TMP_CACHE_DIR}/${CACHE_OBJECT}" ]; then
            printf "INFO: Cache HIT (%s). Restoring .deb archives from datastore...\n" "${CACHE_OBJECT}"
            ${TAR} -xzf "${TMP_CACHE_DIR}/${CACHE_OBJECT}" -C "${APT_ARCHIVE_DIR}"
            CACHE_HIT=1
    else
            printf "INFO: Cache MISS (%s). Fetching packages from upstream repositories...\n" "${CACHE_OBJECT}"
    fi
fi

# --- 2. Install Packages ---
if [ "${CACHE_HIT}" -eq 1 ]; then
        # Install directly from pre-populated /var/cache/apt/archives without network fetch
        # shellcheck disable=SC2086
        DEBIAN_FRONTEND=noninteractive ${NALA} install -y --download-only --no-install-recommends ${PACKAGES}
else
        DEBIAN_FRONTEND=noninteractive ${NALA} update

    # Download packages into /var/cache/apt/archives first so we can bundle them cleanly
    ${APT_GET} clean
    # shellcheck disable=SC2086
    DEBIAN_FRONTEND=noninteractive ${APT_GET} install -y -d --no-install-recommends ${PACKAGES}

    # --- 3. Populate Cache on Miss ---
    if [ "${USE_CACHE}" -eq 1 ] && [ -x "${PUT_DS}" ]; then
            ${MKDIR} -p "${TMP_CACHE_DIR}"
            if ls "${APT_ARCHIVE_DIR}"/*.deb >/dev/null 2>&1; then
                    ${TAR} -czf "${TMP_CACHE_DIR}/${CACHE_OBJECT}" -C "${APT_ARCHIVE_DIR}" .
                    printf "INFO: Uploading package bundle (%s) to datastore bucket '%s'...\n" "${CACHE_OBJECT}" "${CACHE_BUCKET}"
                    "${PUT_DS}" "${CACHE_BUCKET}" "${TMP_CACHE_DIR}/${CACHE_OBJECT}" "root" "distributed" "no" 
                    exit

                   # >/dev/null 2>&1 || \
                   printf "WARN: Failed to upload package cache bundle to datastore.\n" >&2
            fi
    fi

    # Complete installation from downloaded archives
    # shellcheck disable=SC2086
    DEBIAN_FRONTEND=noninteractive ${NALA} install -y --download-only --no-install-recommends ${PACKAGES}
fi

${RM} -rf "${TMP_CACHE_DIR}"
exit 0
#!/bin/sh
#: Name        : InstallPackages.sh
#: Description : Generic manifest-driven nala package installer for Wintersys ADT.
#: Usage       : InstallPackages.sh [-m <manifest_file>] [-h|--help]
#: Dependencies: /bin/sh, /usr/bin/nala (or /usr/bin/apt-get), /bin/grep, /bin/sed
#: Exit Codes  : 0 = Success, 1 = Missing manifest or install failure

set -e

APT_GET="/usr/bin/apt-get"
CAT="/bin/cat"
GREP="/bin/grep"
NALA="/usr/bin/nala"
SED="/bin/sed"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]; then
    ${GREP} '^#:' "$0" | ${SED} 's/^#: //'
    exit 0
fi

# Resolve BUILD_HOME
if [ -f "/home/buildhome.dat" ]; then
    BUILD_HOME="$(${CAT} /home/buildhome.dat | ${SED} 's/[[:space:]]*$//')"
else
    BUILD_HOME="$(cd "$(dirname "$0")/.." && pwd)"
fi

MANIFEST="${BUILD_HOME}/installation/packages.dat"
[ "${1}" = "-m" ] && [ -n "${2}" ] && MANIFEST="${2}"

if [ ! -f "${MANIFEST}" ]; then
    printf "ERROR: Manifest not found: %s\n" "${MANIFEST}" >&2
    exit 1
fi

# Strip comments and blank lines into a space-separated package list
PACKAGES="$(${SED} 's/#.*//; s/^[[:space:]]*//; s/[[:space:]]*$//' "${MANIFEST}" | ${GREP} -v '^$' | /usr/bin/tr '\n' ' ')"

if [ -z "${PACKAGES}" ]; then
    exit 0
fi

# Bootstrap nala if not yet installed
if [ ! -x "${NALA}" ]; then
    DEBIAN_FRONTEND=noninteractive ${APT_GET} update -qq
    DEBIAN_FRONTEND=noninteractive ${APT_GET} install -y -qq nala
fi

# Update and install all manifest packages in one transaction
DEBIAN_FRONTEND=noninteractive ${NALA} update
# shellcheck disable=SC2086
DEBIAN_FRONTEND=noninteractive ${NALA} install -y --no-install-recommends ${PACKAGES}
