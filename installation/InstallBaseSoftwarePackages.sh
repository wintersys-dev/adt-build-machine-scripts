#!/bin/sh
set -e

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

log_status_messages_script="${BUILD_HOME}/helpers/services/LogStatusMessages.sh"

status () {
        "${log_status_messages_script}" "${1}"
}

if [ -f ${BUILD_HOME}/installation/software_packages.dat ]
then
	/bin/cp ${BUILD_HOME}/installation/software_packages.dat ${BUILD_HOME}/configuration
else
	status "Failed to obtain base software package list"
	exit 1
fi
 
all_packages=""

while IFS= read -r line || [ -n "${line}" ]
do
        # Strip inline/full comments and trim leading/trailing whitespace
        packages="$("${PRINTF}" "%s" "${line}" | "${SED}" 's/#.*//; s/^[[:space:]]*//; s/[[:space:]]*$//')"

        if [ -n "${packages}" ]
        then
                all_packages="${all_packages} ${packages}"
        fi
done < "${BUILD_HOME}/configuration/software-packages.dat"

if [ -n "${all_packages}" ]
then
        # shellcheck disable=SC2086
        "${BUILD_HOME}/installation/nala_wrapper.sh" install ${all_packages} -y --no-install-recommends
fi

