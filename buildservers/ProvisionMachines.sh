#!/bin/sh
#: Name:        ProvisionMachines.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (ProvisionMachines.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ProvisionMachines.sh [options]
#:              ProvisionMachines.sh [-h|--help]
###################################################################################
# License Agreement:
# This file is part of The Wintersys Agile Deployment Toolkit.
# The Agile Deployment Toolkit is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
# The Agile Deployment Toolkit is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
# You should have received a copy of the GNU General Public License
# along with The Agile Deployment Toolkit.  If not, see <http://gnu.org>.
############################################################################
set -e

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
get_zone_id_script="${BUILD_HOME}/services/dns/GetZoneID.sh"
build_machine_script="${BUILD_HOME}/buildservers/BuildMachine.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
REGION="$("${get_variable_value_script}" REGION)"
TOKEN="$("${get_variable_value_script}" TOKEN)"
VPC_IP_RANGE="$("${get_variable_value_script}" VPC_IP_RANGE)"
VPC_NAME="$("${get_variable_value_script}" VPC_NAME)"
DNS_SECURITY_KEY="$("${get_variable_value_script}" DNS_SECURITY_KEY)"
DNS_USERNAME="$("${get_variable_value_script}" DNS_USERNAME)"
DNS_CHOICE="$("${get_variable_value_script}" DNS_CHOICE)"
AUTH_DNS_SECURITY_KEY="$("${get_variable_value_script}" AUTH_DNS_SECURITY_KEY)"
AUTH_DNS_USERNAME="$("${get_variable_value_script}" AUTH_DNS_USERNAME)"
AUTH_DNS_CHOICE="$("${get_variable_value_script}" AUTH_DNS_CHOICE)"
AUTH_SERVER_URL="$("${get_variable_value_script}" AUTH_SERVER_URL)"
WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"

vault_password_file="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/.ansible_vault_pass"
vault="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/.ansible_vault.yaml"
inventory="${BUILD_HOME}/services/security/firewall/linode/ansible/inventory.ini"

. ${BUILD_HOME}/runtime/ansible-env/bin/activate

"${WGET}" https://raw.githubusercontent.com/linode/ansible_linode/main/requirements.txt -O ${BUILD_HOME}/runtime/ansible-env/requirements.txt

if [ $? -eq 0 ]
then
	cat << 'EOF' > "${BUILD_HOME}/runtime/ansible-env/requirements.txt"
linode_api4>=5.46.1
polling==0.3.2
ansible-specdoc>=0.0.20
EOF
fi

pip install --upgrade -r ${BUILD_HOME}/runtime/ansible-env/requirements.txt

${ECHO} "1234" > ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/.ansible_vault_pass
${CHOWN} root:root ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/.ansible_vault_pass
${CHMOD} 600 ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/.ansible_vault_pass

python_version="$(${BUILD_HOME}/runtime/ansible-env/bin/python --version)"

if [ "$(${ECHO} ${python_version} | ${TR} -cd '.' | "${WC}" -m)" = "2" ]
then
	python_version="$(${ECHO} "${python_version}" | ${SED} 's/\.[0-9]$//' | "${AWK}" '{print $NF}')"
fi

#/bin/echo "ansible_python_interpreter=${BUILD_HOME}/runtime/ansible-env/bin/python${python_version}" >> ${BUILD_HOME}/services/server/ansible/linode/inventory.ini

if [ -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/EMERGENCY_PASSWORD ]
then
	emergency_password="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/EMERGENCY_PASSWORD)"
else
	emergency_password="$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-16)"
	"${ECHO}" "${emergency_password}" > ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/EMERGENCY_PASSWORD
fi

if [ "${DNS_CHOICE}" = "cloudflare" ]
then
	name="$(${ECHO} ${WEBSITE_URL} | ${AWK} -F'.' '{print $1}')"
	zone_name="$(${ECHO} ${WEBSITE_URL} | ${AWK} -F'.' '{$1=""}1' | "${SED}" -e 's/^ //g' -e 's/ /./g')"
	zone_id="$("${get_zone_id_script}" "${zone_name}")"
fi

if [ "${AUTH_DNS_CHOICE}" = "cloudflare" ]
then
	name="$(${ECHO} ${AUTH_SERVER_URL} | ${AWK} -F'.' '{print $1}')"
	zone_name="$(${ECHO} ${AUTH_SERVER_URL} | ${AWK} -F'.' '{$1=""}1' | "${SED}" -e 's/^ //g' -e 's/ /./g')"
	auth_zone_id="$("${get_zone_id_script}" "${zone_name}")"
fi

cloudflare_access="0"
if [ "${DNS_CHOICE}" = "cloudflare" ]
then
	if [ "$(${ECHO}  ${DNS_SECURITY_KEY} | ${GREP} ':::')" != "" ]
	then
		dns_security_token="$(${ECHO} ${DNS_SECURITY_KEY} | ${AWK} -F':::' '{print $NF}')"
		${CAT} << EOF > "${vault}"
cloudflare_api_token: ${dns_security_token}
EOF
cloudflare_access="1"
else
	${CAT} << EOF > "${vault}"
cloudflare_global_api_key: "${DNS_SECURITY_KEY}"
EOF
cloudflare_access="1"
	fi
fi

if [ "${AUTH_DNS_CHOICE}" = "cloudflare" ] && [ "${cloudflare_access}" = "0" ]
then
	if [ "$(${ECHO}  ${AUTH_DNS_SECURITY_KEY} | ${GREP} ':::')" != "" ]
	then
		dns_security_token="$(${ECHO} ${AUTH_DNS_SECURITY_KEY} | ${AWK} -F':::' '{print $NF}')"
		${CAT} << EOF > "${vault}"
cloudflare_api_token: ${dns_security_token}
EOF
else
	${CAT} << EOF > "${vault}"
cloudflare_global_api_key: "${AUTH_DNS_SECURITY_KEY}"
EOF
	fi
fi

${CAT} << EOF >> "${vault}"
linode_api_token: ${TOKEN}
cloudflare_email: "${AUTH_DNS_USERNAME}"
cloudflare_zone_id: "${zone_id}"
cloudflare_auth_zone_id: "${auth_zone_id}"
emergency_password: ${emergency_password}
path_to_vault_file: ${vault}
EOF

ansible-vault encrypt --vault-password-file=${vault_password_file} "${vault}"

#is this needed
ansible-galaxy collection install linode.cloud

subnet_id_file="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/subnet_id"

if [ ! -d ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/playbooks ]
then
	"${MKDIR}" -p ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/playbooks
fi

cat << EOF > "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/playbooks/ansible-vpc.yaml"
vpc_label: ${VPC_NAME}
vpc_region: ${REGION}
vpc_desc: "Main ADT infrastructure VPC created via Ansible"
subnetwork_label: "adt-subnet"
subnetwork_ipv4: "${VPC_IP_RANGE}"
subnetwork_desc: "Subnet for infrastructure servers"
subnet_id_file: ${subnet_id_file}
path_to_vault_file: ${vault}
EOF

ansible-playbook --vault-password-file ${vault_password_file} -i ${inventory} ${BUILD_HOME}/services/server/ansible/linode/create_vpc.yaml -e "@${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/playbooks/ansible-vpc.yaml"

subnet_id="$(${GREP} SUBNET_ID ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/subnet_id | ${AWK} -F'=' '{print $NF}')"
"${ECHO}" "Subnet ID set to: ${subnet_id}"

#${BUILD_HOME}/buildservers/BuildMachine.sh "adt-authenticator" "auth" "1" "${subnet_id}"
#${BUILD_HOME}/buildservers/BuildMachine.sh "adt-autoscaler" "as" "1" "${subnet_id}"
#${BUILD_HOME}/buildservers/BuildMachine.sh "adt-reverseproxy" "rp" "1" "${subnet_id}"
"${build_machine_script}" "adt-webserver" "ws" "1" "${subnet_id}"
#${BUILD_HOME}/buildservers/BuildMachine.sh "adt-webserver" "ws" "2" "${subnet_id}"
"${build_machine_script}" "adt-database" "db" "1" "${subnet_id}"
#exit

#for pid in ${pids}
#do
#        wait ${pid}
#done

pids=""
#${BUILD_HOME}/buildservers/BuildMachine.sh "adt-authenticator" "auth" "1" "${subnet_id}" &
#pids="${pids} $!"
#${BUILD_HOME}/buildservers/BuildMachine.sh "adt-autoscaler" "as" "1" "${subnet_id}" &
#pids="${pids} $!"
#${BUILD_HOME}/buildservers/BuildMachine.sh "adt-reverseproxy" "rp" "1" "${subnet_id}" &
#pids="${pids} $!"
#${BUILD_HOME}/buildservers/BuildMachine.sh "adt-webserver" "ws" "1" "${subnet_id}" &
#pids="${pids} $!"
#${BUILD_HOME}/buildservers/BuildMachine.sh "adt-webserver" "ws" "2" "${subnet_id}" &
#pids="${pids} $!"
#${BUILD_HOME}/buildservers/BuildMachine.sh "adt-database" "db" "1" "${subnet_id}" &
#pids="${pids} $!"

for pid in ${pids}
do
	wait ${pid}
done
