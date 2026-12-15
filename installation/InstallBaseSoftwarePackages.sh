#!/bin/sh
set -e

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

while IFS= read -r line || [ -n "${line}" ]
do
	# Strip inline/full comments and trim leading/trailing whitespace
	packages="$("${PRINTF}" "%s" "${line}" | "${SED}" 's/#.*//; s/^[[:space:]]*//; s/[[:space:]]*$//')"

	if [ -n "${packages}" ]
	then
		# shellcheck disable=SC2086
		"${BUILD_HOME}/installation/nala_wrapper.sh" install ${packages} -y --no-install-recommends
	fi
done < "${BUILD_HOME}/installation/packages.dat"

