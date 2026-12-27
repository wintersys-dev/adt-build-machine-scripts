  --------3 different modes

  # 1. Single-token export: Any VM -> S3 Datastore (also uploads .qcow2.sha256 sidecar)
TransferSnapshot.sh --source linode --instance-id 123456 --instance-ip 203.0.113.10 \
  --to-datastore --name "wintersys-golden-20261227"

# 2. Single-token automated build: S3 Datastore -> Any Target Provider (via ResolveSnapshotImage.sh)
ResolveSnapshotImage.sh --provider exoscale --region ch-gva-2 --name "wintersys-golden-20261227"

# 3. Direct interactive transfer: Any VM -> Any Target Provider
TransferSnapshot.sh --source linode --instance-id 123456 --instance-ip 203.0.113.10 \
  --target exoscale --region ch-gva-2 --name "wintersys-golden-20261227"



#In create server

  if [ "${BUILD_FROM_SNAPSHOT:-0}" -eq 1 ] && [ -n "${SNAPSHOT_NAME:-}" ]; then
	SERVER_IMAGE="$("${HOME}/utilities/snapshot/ResolveSnapshotImage.sh" \
		--provider "${CLOUDHOST}" \
		--name "${SNAPSHOT_NAME}" \
		--region "${REGION}" \
		--datastore-bucket "${DATASTORE_BUCKET}")" \
		|| { "${PRINTF:-printf}" "ERROR: Failed to resolve snapshot %s\n" "${SNAPSHOT_NAME}" >&2; exit 1; }
fi

