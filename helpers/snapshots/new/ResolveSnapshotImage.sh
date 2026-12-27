#!/bin/sh
#: Name:        ResolveSnapshotImage.sh
#: Purpose:     Resolves a provider-native Image/Template ID for a named Wintersys snapshot,
#:              importing it from the datastore automatically if not yet registered in that region.
#: Author:      Peter Winter
#: Date:        27/12/2026
#: Version:     1.0
#:
#: Usage:       ResolveSnapshotImage.sh --provider PROVIDER --name SNAPSHOT_NAME --region REGION --datastore-bucket BUCKET
set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TRANSFER_SCRIPT="${SCRIPT_DIR}/TransferSnapshot.sh"

PROVIDER=""
SNAPSHOT_NAME=""
REGION=""
DATASTORE_BUCKET=""
DATASTORE_ENDPOINT="${DATASTORE_ENDPOINT:-}"

die() { "${PRINTF:-printf}" "ERROR: %s\n" "$*" >&2; exit 1; }

while [ "$#" -gt 0 ]; do
	case "$1" in
		--provider)           [ "$#" -ge 2 ] || die "Missing provider"; PROVIDER="$2"; shift 2 ;;
		--name)               [ "$#" -ge 2 ] || die "Missing name"; SNAPSHOT_NAME="$2"; shift 2 ;;
		--region)             [ "$#" -ge 2 ] || die "Missing region"; REGION="$2"; shift 2 ;;
		--datastore-bucket)   [ "$#" -ge 2 ] || die "Missing datastore-bucket"; DATASTORE_BUCKET="$2"; shift 2 ;;
		--datastore-endpoint) [ "$#" -ge 2 ] || die "Missing datastore-endpoint"; DATASTORE_ENDPOINT="$2"; shift 2 ;;
		*)                    die "Unknown argument: $1" ;;
	esac
done

[ -n "${PROVIDER}" ] && [ -n "${SNAPSHOT_NAME}" ] || die "--provider and --name are required"

lookup_existing_id() {
	case "${PROVIDER}" in
		linode)
			PROTO="https://"
			API_HOST="https://linode.com"
			curl -fsSL -H "Authorization: Bearer ${LINODE_TOKEN}" "${PROTO}${API_HOST}/v4/images" 2>/dev/null \

				| jq -r --arg l "${SNAPSHOT_NAME}" '[.data[] | select(.label == $l and .status == "available")][0].id // empty'
			;;
		exoscale)
			exo compute instance-template list --visibility private --zone "${REGION}" -O json 2>/dev/null \

				| jq -r --arg n "${SNAPSHOT_NAME}" '[.[] | select(.name == $n)][0].id // empty'
			;;
		digitalocean)
			doctl compute image list-user --format ID,Name --no-header 2>/dev/null \
				| "${AWK:-awk}" -v n="${SNAPSHOT_NAME}" '$2 == n {print $1; exit}'
			;;
		vultr)
			vultr-cli snapshot list -o json 2>/dev/null \

				| jq -r --arg d "${SNAPSHOT_NAME}" '[.snapshots[] | select(.description == $d and .status == "complete")][0].id // empty'
			;;
	esac
}

EXISTING_ID="$(lookup_existing_id || true)"
if [ -n "${EXISTING_ID}" ]; then
	"${PRINTF:-printf}" '%s\n' "${EXISTING_ID}"
	exit 0
fi

[ -n "${DATASTORE_BUCKET}" ] || die "Snapshot '${SNAPSHOT_NAME}' not found on ${PROVIDER} and --datastore-bucket not set"

ENDPOINT_ARG=""
[ -n "${DATASTORE_ENDPOINT}" ] && ENDPOINT_ARG="--datastore-endpoint ${DATASTORE_ENDPOINT}"

# shellcheck disable=SC2086
exec "${TRANSFER_SCRIPT}" \
	--from-datastore \
	--datastore-bucket "${DATASTORE_BUCKET}" \
	${ENDPOINT_ARG} \
	--target "${PROVIDER}" \
	--region "${REGION}" \
	--name "${SNAPSHOT_NAME}" \
	--print-image-id
