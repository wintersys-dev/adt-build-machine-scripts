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
