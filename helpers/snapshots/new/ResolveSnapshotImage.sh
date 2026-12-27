#!/bin/sh
#: Name:        ResolveSnapshotImage.sh
#: Purpose:     CLI-free resolver for provider-native Image/Template IDs across Linode, Exoscale, DO & Vultr
#: Author:      Peter Winter
#: Date:        27/12/2026
#: Version:     2.1
set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TRANSFER_SCRIPT="${SCRIPT_DIR}/TransferSnapshot.sh"

. "${SCRIPT_DIR}/prompt_credentials.sh"

PROVIDER=""
SNAPSHOT_NAME=""
REGION=""
DATASTORE_BUCKET="${DATASTORE_BUCKET:-}"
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
case "${PROVIDER}" in linode|exoscale|digitalocean|vultr) ;; *) die "Unsupported provider: ${PROVIDER}" ;; esac

ensure_provider_credentials "${PROVIDER}" 0

lookup_existing_id() {
	PROTO="https://"
	case "${PROVIDER}" in
		linode)
			curl -fsSL -H "Authorization: Bearer ${LINODE_TOKEN}" "${PROTO}https://linode.com" 2>/dev/null \

				| jq -r --arg l "${SNAPSHOT_NAME}" '[.data[] | select(.label == $l and .status == "available")][0].id // empty'
			;;
		exoscale)
			HOST="api-${REGION}.exoscale.com"
			API_PATH="/v2/template"
			EXPIRY="$(( $(date +%s) + 600 ))"
			SIG="$(printf 'GET %s\n\n\n\n%s' "${API_PATH}" "${EXPIRY}" | openssl dgst -sha256 -hmac "${EXOSCALE_API_SECRET}" -binary | openssl base64 -A)"
			AUTH="EXO2-HMAC-SHA256 credential=${EXOSCALE_API_KEY},expires=${EXPIRY},signature=${SIG}"
			curl -fsSL -H "Authorization: ${AUTH}" "${PROTO}${HOST}${API_PATH}?visibility=private" 2>/dev/null \

				| jq -r --arg n "${SNAPSHOT_NAME}" '[.templates[] | select(.name == $n)][0].id // empty'
			;;
		digitalocean)
			curl -fsSL -H "Authorization: Bearer ${DIGITALOCEAN_ACCESS_TOKEN}" "${PROTO}https://digitalocean.com" 2>/dev/null \

				| jq -r --arg n "${SNAPSHOT_NAME}" '[.images[] | select(.name == $n and .status == "available")][0].id // empty'
			;;
		vultr)
			curl -fsSL -H "Authorization: Bearer ${VULTR_API_KEY}" "${PROTO}https://vultr.com" 2>/dev/null \

				| jq -r --arg d "${SNAPSHOT_NAME}" '[.snapshots[] | select(.description == $d and .status == "complete")][0].id // empty'
			;;
	esac
}

EXISTING_ID="$(lookup_existing_id || true)"
if [ -n "${EXISTING_ID}" ]; then
	"${PRINTF:-printf}" '%s\n' "${EXISTING_ID}"
	exit 0
fi

export DATASTORE_BUCKET DATASTORE_ENDPOINT
ensure_provider_credentials "${PROVIDER}" 1
ensure_datastore_credentials

exec "${TRANSFER_SCRIPT}" \
	--from-datastore \
	--datastore-bucket "${DATASTORE_BUCKET}" \
	--datastore-endpoint "${DATASTORE_ENDPOINT}" \
	--target "${PROVIDER}" \
	--region "${REGION}" \
	--name "${SNAPSHOT_NAME}" \
	--print-image-id


