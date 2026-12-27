#!/bin/sh
#: Name:        exoscale.sh
#: Purpose:     Exoscale CLI driver for TransferSnapshot.sh (Snapshot export & Custom Template import)
#: Author:      Peter Winter
#: Date:        27/12/2026
#: Version:     1.1

driver_check_dependencies() {
	for CMD in exo curl jq; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for exoscale driver: ${CMD}"
	done
}

driver_export_qcow2() {
	EXO_INST="$1"
	OUT_QCOW2="$2"
	EXO_ZONE="${DST_REGION:-ch-gva-2}"

	SNAP_NAME="wintersys-export-$$"
	log "Creating Exoscale snapshot '${SNAP_NAME}' from instance ${EXO_INST} (${EXO_ZONE})"
	exo compute instance snapshot create "${EXO_INST}" --zone "${EXO_ZONE}" --name "${SNAP_NAME}" >/dev/null \
		|| die "Failed to create Exoscale snapshot"

	SNAP_ID="$(exo compute instance snapshot list --zone "${EXO_ZONE}" -O json \

		| jq -r --arg n "${SNAP_NAME}" '.[] | select(.name == $n) | .id' | head -n 1)"
	[ -n "${SNAP_ID}" ] || die "Could not find Exoscale snapshot ID for ${SNAP_NAME}"

	EXPORT_JSON="$(exo compute instance snapshot export "${SNAP_ID}" --zone "${EXO_ZONE}" -O json)" \
		|| die "Failed to export Exoscale snapshot ${SNAP_ID}"
	EXPORT_URL="$("${PRINTF:-printf}" '%s' "${EXPORT_JSON}" | jq -r '.presigned_url // .url')"
	[ -n "${EXPORT_URL}" ] && [ "${EXPORT_URL}" != "null" ] || die "Missing presigned URL from Exoscale snapshot export"

	log "Downloading exported QCOW2 from Exoscale"
	curl -fsSL -o "${OUT_QCOW2}" "${EXPORT_URL}" || die "Failed to download Exoscale QCOW2"

	exo compute instance snapshot delete "${SNAP_ID}" --zone "${EXO_ZONE}" --force >/dev/null 2>&1 || true
}

driver_import_qcow2() {
	IN_QCOW2="$1"
	QCOW_SHA="$2"
	TPL_NAME="$3"
	EXO_ZONE="${4:-ch-gva-2}"
	SOS_BUCKET="${5:-wintersys-snapshots}"

	log "Uploading ${TPL_NAME}.qcow2 to Exoscale SOS bucket (${SOS_BUCKET})"
	exo storage mb "sos://${SOS_BUCKET}" >/dev/null 2>&1 || true
	exo storage upload "${IN_QCOW2}" "sos://${SOS_BUCKET}/${TPL_NAME}.qcow2" --acl public-read >/dev/null \
		|| die "Failed to upload QCOW2 to Exoscale SOS"

	PROTO="https://"
	SOS_SUB="sos-${EXO_ZONE}"
	SOS_DOM="exo"
	SOS_TLD="io"
	TPL_URL="${PROTO}${SOS_SUB}.${SOS_DOM}.${SOS_TLD}/${SOS_BUCKET}/${TPL_NAME}.qcow2"

	log "Registering Exoscale Custom Template '${TPL_NAME}' in ${EXO_ZONE}"
	REG_JSON="$(exo compute instance-template register \
		"${TPL_NAME}" \
		"${TPL_URL}" \
		"${QCOW_SHA}" \
		--zone "${EXO_ZONE}" \
		--username root \
		--boot-mode legacy \
		-O json)" || die "Exoscale template registration failed"

	exo storage rm "sos://${SOS_BUCKET}/${TPL_NAME}.qcow2" >/dev/null 2>&1 || true
	"${PRINTF:-printf}" '%s\n' "${REG_JSON}" | jq -r '.id'
}

