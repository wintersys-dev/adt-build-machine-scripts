#!/bin/sh
#: Name:        ObtainWholeMachineSnapshot.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (ObtainWholeMachineSnapshot.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       ObtainWholeMachineSnapshot.sh [options]
#:              ObtainWholeMachineSnapshot.sh [-h|--help]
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
list_server_ids_script="${BUILD_HOME}/services/server/ListServerIDs.sh"
mount_datastore_script="${BUILD_HOME}/services/datastore/operations/MountDatastore.sh"
put_to_datastore_script="${BUILD_HOME}/services/datastore/operations/PutToDatastore.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

CLOUDHOST="$("${get_variable_value_script}" CLOUDHOST)"
REGION="$("${get_variable_value_script}" REGION)"
BUILD_IDENTIFIER="$("${get_variable_value_script}" BUILD_IDENTIFIER)"
WEBSITE_URL="$("${get_variable_value_script}" WEBSITE_URL)"
DNS_CHOICE="$("${get_variable_value_script}" DNS_CHOICE)"

"${ECHO}" "Do you want to snapshot an 1. authenticator, 2. reverse proxy, 3. autoscaler, 4. webserver or 5. database machine type?"
"${ECHO}" "Please enter a value between 1 and 5 to make a selection"
read response

while [ "$(${ECHO} "1 2 3 4 5" | ${GREP} "${response}")" = "" ]
do
	"${ECHO}" "Invalid input, please try again"
	read response
done

if [ "${response}" = "1" ]
then
	machine_type="auth"
	machine_label="authenticator"
elif [ "${response}" = "2" ]
then
	machine_type="-rp"
	machine_label="reverseproxy"
elif [ "${response}" = "3" ]
then
	machine_type="-as"
	machine_label="autoscaler"
elif [ "${response}" = "4" ]
then
	machine_type="ws"
	machine_label="webserver"
elif [ "${response}" = "5" ]
then
	machine_type="db"
	machine_label="database"
else
	"${ECHO}" "Unrecognised response"
	exit
fi

if [ ! -d ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots ]
then
	"${MKDIR}" -p ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots
fi

SERVER_USER="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSER)"
SERVER_USER_PASSWORD="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/credentials/SERVERUSERPASSWORD)"

"${ECHO}" "USERNAME:${SERVER_USER}" > ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/credentials.dat
"${ECHO}" "PASSWORD:${SERVER_USER_PASSWORD}" >> ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/credentials.dat

if [ ! -d ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots ]
then
	"${MKDIR}" -p ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots
fi

if [ -f ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/db_credentials.dat.candidate ]
then
	"${CP}" ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/db_credentials.dat.candidate ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/db_credentials.dat
fi

machine_id="$("${list_server_ids_script}" "${machine_type}-${REGION}-${BUILD_IDENTIFIER}" | ${HEAD} -n 1)"

if [ "${machine_id}" = "" ]
then
	"${ECHO}" "Sorry couldn't find a machine of type ${machine_label} to generate a snapshot of"
	"${ECHO}" "I have to exit, please investigate"
	exit
fi

if [ "${CLOUDHOST}" = "digitalocean" ]
then
	machine_name="$(/usr/local/bin/doctl compute droplet list -o json | ${JQ} -r '.[] | select (.id == '${machine_id}' ).name')"

	if [ "${machine_name}" = "" ]
	then
		"${ECHO}" "Couldn't find a machine to snapshot"
		exit
	fi
	if [ "$(/usr/local/bin/doctl compute snapshot list -o json | ${JQ} '.[] | select (.name == "'${machine_name}'").id')" != "" ]
	then
		"${ECHO}" "A snapshot for machine ${machine_name} already exists, delete it and retry if you want to generate a new snapshot"
		exit
	fi

	"${ECHO}" "##############################################################################################"
	"${ECHO}" "################MAKING A SNAPSHOT OF MACHINE: ${machine_name} #####################"
	"${ECHO}" "##############################################################################################"

	/usr/local/bin/doctl compute droplet-action snapshot --snapshot-name "${machine_name}" ${machine_id}

	"${ECHO}" "Trying to verify newly generated snapshot  - this should take less than one minute"
	while [ "$(/usr/local/bin/doctl compute snapshot list -o json | ${JQ} -r '.[] | select (.name == "'${machine_name}'").id')" = "" ]
	do
		"${SLEEP}" 5
	done

	snapshot_id="$(/usr/local/bin/doctl compute snapshot list -o json | ${JQ} -r '.[] | select (.name == "'${machine_name}'").id')"

	"${ECHO}" "Successfully obtained snasphot id:${snapshot_id}"

	"${ECHO}" "Trying to update stored snapshot ids located at: ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat"

	if [ -f ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat ]
	then
		if [ "$(${GREP} ${machine_label} ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat)" != "" ]
		then
			"${SED}" -i "s/.*${machine_label}.*/${machine_label}:${snapshot_id}/" ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat
		else
			"${ECHO}" "${machine_label}:${snapshot_id}" >> ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat
		fi
		"${ECHO}" "Stored snapshot ids updated"
	else
		"${ECHO}" "${machine_label}:${snapshot_id}" > ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat
		"${ECHO}" "Stored snapshot ids generated"
	fi
fi

if [ "${CLOUDHOST}" = "exoscale" ]
then
	region_id="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/CURRENTREGION)"
	machine_name="$(${EXO} compute instance list --zone ${region_id} -O json | ${JQ} -r '.[] | select (.name | contains ( "'${machine_type}'-'${region_id}'-'${BUILD_IDENTIFIER}'")).name' | "${HEAD}" -1)"
	machine_id="$(${EXO} compute instance list --zone ch-gva-2 -O json | ${JQ} -r '.[] | select ( .name == "'${machine_name}'").id')"

	"${ECHO}" "##############################################################################################"
	"${ECHO}" "################MAKING A SNAPSHOT OF MACHINE: ${machine_name} #####################"
	"${ECHO}" "##############################################################################################"

	"${EXO}" compute instance snapshot create -z ${region_id} ${machine_id}
	snapshot_id="$(${EXO} compute instance snapshot list -O json  | ${JQ} -r '.[] | select ( .instance == "'${machine_name}'").id')"
	"${ECHO}" "Is the machine you  are snapshotting  based on 1) ubuntu or 2) debian?"
	"${ECHO}" "Please enter a value of 1 or 2 to make a choice"
	read response

	while [ "$(${ECHO} 1 2 | ${GREP} "${response}")" = "" ]
	do
		"${ECHO}" "Invalid response, try again"
		read response
	done

	if [ "${response}" = "1" ]
	then
		target_os="ubuntu"
	elif [ "${response}" = "2" ]
	then
		target_os="debian"
	else
		"${ECHO}" "Unrecognised response"
		exit
	fi

	snapshot_id="$(${EXO} compute instance-template register --boot-mode legacy --disable-password --from-snapshot ${snapshot_id} --zone ${region_id} --username ${target_os} ${machine_name} -O json | ${JQ} -r '.id')"
fi

if [ "${CLOUDHOST}" = "linode" ]
then
	TOKEN="$("${get_variable_value_script}" TOKEN)"

	machine_name="$("${CURL}" -s -H "Authorization: Bearer ${TOKEN}" "https://api.linode.com/v4/linode/instances" |  ${JQ} -r --argjson machine_id "${machine_id}" '.data[] | select(.id == $machine_id).label')"

	disk_id="$("${CURL}" -s -H "Authorization: Bearer $TOKEN" "https://api.linode.com/v4/linode/instances/${machine_id}/disks" | ${JQ} -r '.data[] | select(.filesystem == "ext4").id')"

	"${ECHO}" "##############################################################################################"
	"${ECHO}" "################MAKING A SNAPSHOT OF MACHINE: ${machine_label} #####################"
	"${ECHO}" "##############################################################################################"

	snapshot_id="$("${CURL}" -s -X POST "https://api.linode.com/v4/images" -H 'Authorization: Bearer '$TOKEN -H 'Content-Type: application/json' -d '{"disk_id": '"${disk_id}"', "label": "'"${machine_name}"'"}' | "${JQ}" -r '.id')"

	"${ECHO}" "Waiting for snapshot to attain 'available' status"

	while [ "$("${CURL}" -s -X GET "https://api.linode.com/v4/images/${snapshot_id}" -H 'Authorization: Bearer '"${TOKEN}" | "${JQ}" -r '.status')" != "available" ]
	do
		"${SLEEP}" 10
	done
fi

if [ "${CLOUDHOST}" = "vultr" ]
then
	export VULTR_API_KEY="$(${CAT} ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/TOKEN)"

	if [ "$(${VULTR} snapshot list -o json | ${JQ} -r '.snapshots[] | select (.description == "'${machine_label}'-'${SERVER_USER}'").id')" != "" ]
	then
		"${ECHO}" "A snapshot of your current machine already exists, please delete it if you want to make a new one"
		exit
	fi

	"${ECHO}" "##############################################################################################"
	"${ECHO}" "################MAKING A SNAPSHOT OF MACHINE: ${machine_label} #####################"
	"${ECHO}" "##############################################################################################"

	"${VULTR}" snapshot create -i ${machine_id} -d "${machine_label}-${SERVER_USER}"
	if [ "$?" = "0" ]
	then
		"${ECHO}" "Waiting to get the id of your snapshot"

		while [ "$(${VULTR} snapshot list -o json | ${JQ} -r '.snapshots[] | select (.description == "'${machine_label}'-'${SERVER_USER}'").id')" = "" ]
		do
			"${SLEEP}" 5
		done

		snapshot_id="$(${VULTR} snapshot list -o json | ${JQ} -r '.snapshots[] | select (.description == "'${machine_label}'-'${SERVER_USER}'").id')"

		"${ECHO}" "Snapshot generated. It has an id of ${snapshot_id}"
	else
		"${ECHO}" "Error creating snapshot...exiting without creating one"
		exit
	fi
fi

"${ECHO}" "Trying to update stored snapshot ids located at: ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat"

if [ -f ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat ]
then
	if [ "$(${GREP} ${machine_label} ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat)" != "" ]
	then
		"${SED}" -i "s;.*${machine_label}.*;${machine_label}:${snapshot_id};" ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat
	else
		"${ECHO}" "${machine_label}:${snapshot_id}" >> ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat
	fi
	"${ECHO}" "Stored snapshot ids updated"
else
	"${ECHO}" "${machine_label}:${snapshot_id}" > ${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat
	"${ECHO}" "Stored snapshot ids generated"
fi

"${ECHO}" "Storing snapshot metadata in the datastore"
#snap_bucket="$(/bin/echo ${WEBSITE_URL} | /bin/sed 's/\./-/g')"
#snap_bucket="${snap_bucket}-${DNS_CHOICE}-snap"

"${mount_datastore_script}" "snap" "local"
"${put_to_datastore_script}" "snap" "${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/snapshot_ids.dat" "root" "local" "no"
"${put_to_datastore_script}" "snap" "${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/db_credentials.dat.candidate" "root" "local" "no"
"${put_to_datastore_script}" "snap" "${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/db_credentials.dat" "root" "local" "no"
"${put_to_datastore_script}" "snap" "${BUILD_HOME}/runtime/wholemachinesnapshots/${WEBSITE_URL}/snapshots/credentials.dat" "root" "local" "no"

cwd="$(${PWD})"
cd ${BUILD_HOME}/runtime/${CLOUDHOST}/test-build/keys
"${TAR}" cvfz keys.tar.gz *BUILD_KEY*
cd ${cwd}

"${put_to_datastore_script}"  ${BUILD_HOME}/runtime/${CLOUDHOST}/${BUILD_IDENTIFIER}/keys/keys.tar.gz ${snap_bucket}
