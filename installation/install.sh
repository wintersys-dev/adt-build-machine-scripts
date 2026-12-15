


BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

for packages in $("${CAT}" ${BUILD_HOME}/installation/packages.dat | "${GREP}" -v '^#')
do
	if [ "${packages}" != "" ]
	then
		${BUILD_HOME}/installation/nala_wrapper.sh install ${packages} -y
	fi
done
