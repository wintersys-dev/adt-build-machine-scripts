#!/bin/sh
#: Name:        vultr.sh
#: Purpose:     Vultr driver for TransferSnapshot.sh (Rescue stream export & Custom Snapshot import)
#: Author:      Peter Winter
#: Date:        27/12/2026
#: Version:     1.0

driver_check_dependencies() {
	for CMD in vultr-cli aws curl jq ssh ssh-keyscan qemu-img; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for vultr driver: ${CMD}"
	done
}

driver_export_qcow2() {
	VULTR_ID="$1"
	OUT_QCOW2="$2"

	VULTR_IP="$(vultr-cli instance get "${VULTR_ID}" -o json | jq -r '.instance.main_ip')"
	[ -n "${VULTR_IP}" ] && [ "${VULTR_IP}" != "null" ] || die "Unable to resolve main_ip for Vultr ${VULTR_ID}"

	log "Booting Vultr instance ${VULTR_ID} into Rescue Mode"
	vultr-cli instance rescue "${VULTR_ID}" >/dev/null || die "Failed to boot Vultr instance into Rescue Mode"

	TRIES=0
	while [ "${TRIES}" -lt 60 ]; do
		sleep 5
		TRIES=$((TRIES + 1))
		if ssh-keyscan -T 3 "${VULTR_IP}" >/dev/null 2>&1; then
			break
		fi
	done
	[ "${TRIES}" -lt 60 ] || die "Timed out waiting for Vultr Rescue SSH on ${VULTR_IP}"

	log "Streaming /dev/vda from ${VULTR_IP} to ${OUT_QCOW2}"
	ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
		"root@${VULTR_IP}" "dd if=/dev/vda bs=4M status=none" \
		| qemu-img convert -f raw -O qcow2 -c /dev/stdin "${OUT_QCOW2}" \
		|| die "Failed to stream and convert Vultr disk"

	vultr-cli instance halt "${VULTR_ID}" >/dev/null 2>&1 || true
}

driver_import_qcow2() {
	IN_QCOW2="$1"
	_SHA256="$2"
	SNAP_DESC="$3"
	_REGION="$4"
	OBJ_BUCKET="${5:-wintersys-snapshots}"

	CLUSTER_HOST="${VULTR_OBJ_CLUSTER:https://vultrobjects.com}"
	PROTO="https://"
	OBJ_EP="${PROTO}${CLUSTER_HOST}"
	OBJ_KEY="${SNAP_DESC}.qcow2"

	log "Staging ${OBJ_KEY} to Vultr Object Storage (${OBJ_BUCKET})"
	aws --endpoint-url "${OBJ_EP}" s3 mb "s3://${OBJ_BUCKET}" >/dev/null 2>&1 || true
	aws --endpoint-url "${OBJ_EP}" s3 cp "${IN_QCOW2}" "s3://${OBJ_BUCKET}/${OBJ_KEY}" --acl public-read >/dev/null \
		|| die "Failed to upload QCOW2 to Vultr Object Storage"

	SNAP_URL="${PROTO}${OBJ_BUCKET}.${CLUSTER_HOST}/${OBJ_KEY}"

	log "Creating Vultr Snapshot '${SNAP_DESC}' from ${SNAP_URL}"
	SNAP_ID="$(vultr-cli snapshot create --url "${SNAP_URL}" --description "${SNAP_DESC}" -o json | jq -r '.snapshot.id')"
	[ -n "${SNAP_ID}" ] && [ "${SNAP_ID}" != "null" ] || die "Vultr snapshot creation failed"

	TRIES=0
	while [ "${TRIES}" -lt 120 ]; do
		sleep 10
		TRIES=$((TRIES + 1))
		STATUS="$(vultr-cli snapshot get "${SNAP_ID}" -o json | jq -r '.snapshot.status')"
		[ "${STATUS}" = "complete" ] && break
		[ "${STATUS}" = "deleted" ] && die "Vultr snapshot failed during import"
	done

	aws --endpoint-url "${OBJ_EP}" s3 rm "s3://${OBJ_BUCKET}/${OBJ_KEY}" >/dev/null 2>&1 || true
	"${PRINTF:-printf}" '%s\n' "${SNAP_ID}"
}

