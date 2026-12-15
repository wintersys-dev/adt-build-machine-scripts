



for packages in "`/bin/cat ${BUILD_HOME}/installation/pachages.dat | /bin/grep -v '^#'`"
do
        ./nala* install ${packages} -y
done
