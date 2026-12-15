


if [ "$(${GREP} "^SSLCERTCLIENT:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} SSLCERTCLIENT:acme)" != "" ]
then
  ${BUILD_HOME}/installation/InstallAcme.sh
elif [ "$(${GREP} "^SSLCERTCLIENT:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} SSLCERTCLIENT:lego)" != "" ]
then
  ${BUILD_HOME}/installation/InstallLego.sh
fi

${BUILD_HOME}/installation/InstallCloudhostTools.sh

if [ "$(${GREP} "^FAIL2BAN:*" ${BUILD_HOME}/configuration/software.dat | ${GREP} active)" != "" ]
then
  ${BUILD_HOME}/installation/InstallFail2Ban.sh
fi

if [ "$(${GREP} "^FIREWALL:*" ${BUILD_HOME}/configuration/software.dat | ${AWK} -F':' '{print $2}')" = "iptables" ]
then
  ${BUILD_HOME}/installation/InstallIPTables.sh
fi

#the policy is to install all of these tools
${BUILD_HOME}/installation/InstallS5CMD.sh
