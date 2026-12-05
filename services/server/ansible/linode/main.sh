#!/bin/sh
#: Name:        main.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (main.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       main.sh [options]
#:              main.sh [-h|--help]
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

get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
get_operating_system_version_script="${BUILD_HOME}/services/server/GetOperatingSystemVersion.sh"
configure_native_firewall_script="${BUILD_HOME}/services/security/firewall/ConfigureNativeFirewall.sh"

set -x

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

CLOUDHOST="$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST)"
BUILD_IDENTIFIER="$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER)"

if [ ! -d ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ansible-env ]
then
	"${MKDIR}" -p ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ansible-env
fi

python_version="$(python3 --version | ${AWK} '{print $NF}' | cut -d. -f1,2)"

apt update
apt install -yy -q python${python_version}-venv

# 1. Create a virtual environment (e.g., named 'ansible-env')
python3 -m venv ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ansible-env

# 2. Activate the virtual environment
. ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ansible-env/bin/activate

# 3. Upgrade pip and install the requirements securely
pip install --upgrade pip

"${WGET}" https://raw.githubusercontent.com/linode/ansible_linode/main/requirements.txt -O ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ansible-env/requirements.txt

if [ $? -eq 0 ]
then
	cat << 'EOF' > "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ansible-env/requirements.txt"
linode_api4>=5.46.1
polling==0.3.2
ansible-specdoc>=0.0.20
EOF
fi

pip install --upgrade -r ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ansible-env/requirements.txt

apt install -yy -q ansible-core

server_size="${1}"
server_name="${2}"

BUILD_HOME="$(cat /home/buildhome.dat)"
CLOUDHOST="$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_CLOUDHOST)"
BUILD_IDENTIFIER="$(${CAT} ${BUILD_HOME}/runtime/ACTIVE_BUILD_IDENTIFIER)"

BUILDOS="$("${get_variable_value_script}" BUILDOS)"
BUILDOS_VERSION="$("${get_variable_value_script}" BUILDOS_VERSION)"
REGION="$("${get_variable_value_script}" REGION)"
DDOS_PROTECTION="$("${get_variable_value_script}" ENABLE_DDOS_PROTECTION)"
VPC_IP_RANGE="$("${get_variable_value_script}" VPC_IP_RANGE)"
VPC_NAME="$("${get_variable_value_script}" VPC_NAME)"
ACTIVE_FIREWALL="$("${get_variable_value_script}" ACTIVE_FIREWALLS)"
ALGORITHM="$("${get_variable_value_script}" ALGORITHM)"
BUILD_FROM_SNAPSHOT="$("${get_variable_value_script}" BUILD_FROM_SNAPSHOT)"
SERVER_USER="$("${get_variable_value_script}" SERVER_USER)"
OS_CHOICE="$("${get_operating_system_version_script}" ${CLOUDHOST} ${BUILDOS} ${BUILDOS_VERSION} | ${SED} "s/'//g")"
BUILD_KEY="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/id_${ALGORITHM}_AGILE_DEPLOYMENT_BUILD_KEY_${BUILD_IDENTIFIER}"

echo "1234" > ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/.ansible_vault_pass
chown root:root ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/.ansible_vault_pass
chmod 600 ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/.ansible_vault_pass

cloud_config="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/cloud-init/webserver.yaml"
machine_type="adt-webserver"
firewall_id="$("${configure_native_firewall_script}" "${machine_type}" | ${GREP} 'ADT_FIREWALL_ID:' | "${AWK}" -F':' '{print  $NF}')"

linode_api_key="$(${CAT} /root/.config/linode-cli | ${GREP} '^token' | "${AWK}" '{print $NF}')"
echo "linode_api_key: ${linode_api_key}" > ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/.ansible_vault.yaml
unset linode_api_key

#ansible-vault encrypt --vault-password-file=${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/.ansible_vault_pass "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/.ansible_vault.yaml"

#linode_api_token="$(/bin/cat /root/.config/linode-cli | /bin/grep '^token' | /usr/bin/awk '{print $NF}')"
if [ -f ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/EMERGENCY_PASSWORD ]
then
	emergency_password="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/EMERGENCY_PASSWORD)"
else
	emergency_password="$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-16)"
	"${ECHO}" "${emergency_password}" > ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/EMERGENCY_PASSWORD
fi

#is this needed
ansible-galaxy collection install linode.cloud

#if ( [ "$(/usr/local/bin/linode-cli vpcs list --no-defaults --json | /usr/bin/jq -r '.[] | select (.label == "'${VPC_NAME}'").id')" = "" ] )
#then
#       /usr/local/bin/linode-cli vpcs create --no-defaults --label ${VPC_NAME} --region ${REGION} --subnets.label adt-subnet --subnets.ipv4 ${VPC_IP_RANGE}
#fi
#
#vpc_id="$(/usr/local/bin/linode-cli vpcs list --no-defaults --json | /usr/bin/jq -r '.[] | select (.label == "'${VPC_NAME}'").id')"
#subnet_id="$(/usr/local/bin/linode-cli vpcs subnets-list ${vpc_id} --no-defaults --json  | /usr/bin/jq  -r '.[] | select (.label == "adt-subnet").id')"
#

image="${OS_CHOICE}"
if [ "${BUILD_FROM_SNAPSHOT}" = "1" ]
then
	image="${snapshot_id}"
fi

server_ips_file="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ips/${server_name}"
webserver_ready_file="/home/${SERVER_USER}/runtime/WEBSERVER_READY"
subnet_id_file="${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/subnet_id"

cat << EOF > "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ansible-vpc.yaml"
vpc_label: ${VPC_NAME}
vpc_region: ${REGION}
vpc_desc: "Main ADT infrastructure VPC created via Ansible"
subnetwork_label: "adt-subnet"
subnetwork_ipv4: "${VPC_IP_RANGE}"
subnetwork_desc: "Subnet for infrastructure servers"
subnet_id_file: ${subnet_id_file}
path_to_vault_file: ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/.ansible_vault.yaml
EOF

ansible-playbook --vault-password-file ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/.ansible_vault_pass -i ${BUILD_HOME}/services/server/ansible/linode/inventory.ini ${BUILD_HOME}/services/server/ansible/linode/create_vpc.yaml -e "@${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ansible-vpc.yaml"
subnet_id="$(${GREP} SUBNET_ID ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/subnet_id | ${AWK} -F'=' '{print $NF}')"

cat << EOF > "${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ansible-${machine_type}.yaml"
server_name: ${server_name}
region: ${REGION}
server_size: ${server_size}
image: ${image}
emergency_password: ${emergency_password}
firewall_id: ${firewall_id}
subnet_id: ${subnet_id}
path_to_user_data: ${cloud_config}
server_user: ${SERVER_USER}
server_ips_file: ${server_ips_file}
build_key: ${BUILD_KEY}
path_to_vault_file: ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/.ansible_vault.yaml
EOF

ansible-playbook --vault-password-file ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/.ansible_vault_pass -i ${BUILD_HOME}/services/server/ansible/linode/inventory.ini ${BUILD_HOME}/services/server/ansible/linode/create_linode.yaml -e "@${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/ansible-${machine_type}.yaml"
