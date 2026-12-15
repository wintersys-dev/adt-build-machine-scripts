#!/bin/sh
set -e

if [ -r /home/homedir.dat ]; then
    IFS= read -r HOME < /home/homedir.dat || true
elif [ -r /home/buildhome.dat ]; then
    IFS= read -r HOME < /home/buildhome.dat || true
fi

[ -n "${HOME:-}" ] && [ -d "${HOME}" ] || { echo "ERROR: Invalid HOME." >&2; exit 1; }

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
    echo "Usage: $0 [--refresh-cache] [--cache-ttl DAYS] <nala-args...>"
    exit 0
fi

REFRESH_CACHE="${REFRESH_PKG_CACHE:-0}"
CACHE_TTL_DAYS="${PKG_CACHE_TTL_DAYS:-7}"
APT_ARCHIVES="/var/cache/apt/archives"
TMP_CACHE="${HOME}/runtime/tmp/nala-cache-$$"
APT_CONFIG="/etc/apt/apt.conf.d/99-keep-debs-$$"
LOCK_FILE="/run/lock/nala-wrapper.lock"

# Parse wrapper flags
while [ $# -gt 0 ]; do
    case "$1" in
        --refresh-cache) REFRESH_CACHE=1; shift ;;
        --cache-ttl)     CACHE_TTL_DAYS="$2"; shift 2 ;;
        *)               break ;;
    esac
done

cleanup() {
    rm -f "${APT_CONFIG}"
    rm -rf "${TMP_CACHE}"
}
trap cleanup EXIT HUP INT TERM

mkdir -p /run/lock "${HOME}/runtime/tmp" "${TMP_CACHE}"

# Atomic process lock (automatically released even on kill -9)
exec 9>"${LOCK_FILE}"
flock -x 9

DS_OPS="${HOME}/services/datastore/operations"
[ -d "${DS_OPS}" ] || DS_OPS="${HOME}/providerscripts/datastore"

IS_INSTALL=0
BUNDLE_RESTORED=0

if [ "${1:-}" = "install" ]; then
    # Purge conflicting firewall persistence packages if installing ufw
    for arg in "$@"; do
        case "${arg}" in
            ufw|ufw=*)
                if dpkg -s netfilter-persistent >/dev/null 2>&1 || dpkg -s iptables-persistent >/dev/null 2>&1; then
                    echo "INFO: Removing conflicting netfilter-persistent packages..."
                    DEBIAN_FRONTEND=noninteractive apt-get purge -y netfilter-persistent iptables-persistent >/dev/null 2>&1 || true
                fi
                break
                ;;
        esac
    done

    if [ -x "${DS_OPS}/MountDatastore.sh" ]; then
        IS_INSTALL=1
        OS_CODENAME="$(awk -F= '/^VERSION_CODENAME=/{print $2}' /etc/os-release 2>/dev/null || echo linux)"
        OS_ARCH="$(dpkg --print-architecture 2>/dev/null || echo amd64)"
        BUNDLE_FILE="${OS_CODENAME}-${OS_ARCH}-debs.tar.gz"

        printf 'APT::Keep-Downloaded-Packages "true";\n' > "${APT_CONFIG}"
        echo "man-db man-db/auto-update boolean false" | debconf-set-selections 2>/dev/null || true

        "${DS_OPS}/MountDatastore.sh" "software-cache" distributed >/dev/null 2>&1 || true

        # Restore cached .deb files if fresh and valid
        if [ "${REFRESH_CACHE}" -eq 0 ] && \
           "${DS_OPS}/GetFromDatastore.sh" "software-cache" "${BUNDLE_FILE}" "${TMP_CACHE}" >/dev/null 2>&1 && \
           [ -f "${TMP_CACHE}/${BUNDLE_FILE}" ]; then

            if tar -tzf "${TMP_CACHE}/${BUNDLE_FILE}" | awk '/^\// || /\.\./ {exit 1}'; then
                tar -xzf "${TMP_CACHE}/${BUNDLE_FILE}" -C "${TMP_CACHE}" --no-same-owner 2>/dev/null || true
                CREATED_EPOCH="$(cat "${TMP_CACHE}/created_at" 2>/dev/null || echo 0)"
                NOW_EPOCH="$(date +%s)"

                if [ "${CREATED_EPOCH}" -gt 0 ] && [ $((NOW_EPOCH - CREATED_EPOCH)) -le $((CACHE_TTL_DAYS * 86400)) ]; then
                    cp -n "${TMP_CACHE}/archives/"*.deb "${APT_ARCHIVES}/" 2>/dev/null || true
                    BUNDLE_RESTORED=1
                    echo "INFO: Restored .deb cache (${BUNDLE_FILE})."
                fi
            fi
        fi

        DEBIAN_FRONTEND=noninteractive nala update < /dev/null
    fi
fi

BEFORE_COUNT="$(find "${APT_ARCHIVES}" -maxdepth 1 -name '*.deb' | wc -l)"
RETRY=0
MAX_RETRIES=5

while [ "${RETRY}" -lt "${MAX_RETRIES}" ]; do
    RETRY=$((RETRY + 1))
    STATUS=0

    DEBIAN_FRONTEND=noninteractive nala "$@" < /dev/null || STATUS=$?

    if [ "${STATUS}" -eq 0 ]; then
        AFTER_COUNT="$(find "${APT_ARCHIVES}" -maxdepth 1 -name '*.deb' | wc -l)"

        # Upload bundle only if new .deb files were downloaded
        if [ "${IS_INSTALL}" -eq 1 ] && [ "${AFTER_COUNT}" -gt 0 ] && \
           { [ "${BUNDLE_RESTORED}" -eq 0 ] || [ "${AFTER_COUNT}" -gt "${BEFORE_COUNT}" ]; }; then

            mkdir -p "${TMP_CACHE}/upload/archives"
            date +%s > "${TMP_CACHE}/upload/created_at"
            cp -f "${APT_ARCHIVES}/"*.deb "${TMP_CACHE}/upload/archives/" 2>/dev/null || true

            tar -czf "${TMP_CACHE}/${BUNDLE_FILE}" -C "${TMP_CACHE}/upload" created_at archives
            "${DS_OPS}/PutToDatastore.sh" "software-cache" "${TMP_CACHE}/${BUNDLE_FILE}" root distributed yes || \
                echo "WARN: Cache upload failed."
        fi

        exit 0
    fi

    echo "WARN: Nala failed (attempt ${RETRY}/${MAX_RETRIES}). Repairing and retrying..."
    dpkg --configure -a >/dev/null 2>&1 || true
    [ "${RETRY}" -lt "${MAX_RETRIES}" ] && sleep 5
done

echo "ERROR: Nala failed after ${MAX_RETRIES} attempts." >&2
exit "${STATUS}"

