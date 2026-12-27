#!/bin/sh
#: Name:        exoscale.sh
#: Purpose:     Exoscale CLI driver for TransferSnapshot.sh (Snapshot export & Custom Template import)
#: Author:      Peter Winter
#: Date:        27/12/2026
#: Version:     1.0

driver_check_dependencies() {
	for CMD in exo curl jq; do
		command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for exoscale driver: ${CMD}"
	done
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
	SOS_HOST="sos-${EXO_ZONE}.exo.io"
	TPL_URL="${PROTO}${SOS_HOST}/${SOS_BUCKET}/${TPL_NAME}.qcow2"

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
	"${PRINTF:-printf}" '%s' "${REG_JSON}" | jq -r '.id'
}


driver_import_qcow2() {
	IN_QCOW2="$1"
	QCOW_SHA="$2"
	TPL_NAME="$3"
	EXO_ZONE="${4:-ch-gva-2}"
	SOS_BUCKET="${5:-wintersys-snapshots}"

	log "Uploading ${TPL_NAME}.qcow2 to Exoscale SOS bucket (${SOS_BUCKET})"
	exo storage mb "sos://${SOS_BUCKET}" >/dev/null 2>&1 || true
	exo storage upload "${IN_QCOW2}" "sos://${SOS_BUCKET}/${TPL_NAME}.qcow2" --acl public-read \
		|| die "Failed to upload QCOW2 to Exoscale SOS"

	PROTO="https://"
	SOS_HOST="sos-${EXO_ZONE}.exo.io"
	TPL_URL="${PROTO}${SOS_HOST}/${SOS_BUCKET}/${TPL_NAME}.qcow2"

	log "Registering Exoscale Custom Template '${TPL_NAME}' in ${EXO_ZONE}"
	exo compute instance-template register \
		"${TPL_NAME}" \
		"${TPL_URL}" \
		"${QCOW_SHA}" \
		--zone "${EXO_ZONE}" \
		--username root \
		--boot-mode legacy \
		|| die "Exoscale template registration failed"

	exo storage rm "sos://${SOS_BUCKET}/${TPL_NAME}.qcow2" >/dev/null 2>&1 || true
}
