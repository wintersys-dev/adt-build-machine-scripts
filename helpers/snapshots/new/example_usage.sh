# Linode -> Exoscale
TransferSnapshot.sh --source linode --instance-id 123456 --instance-ip 203.0.113.10 \
  --target exoscale --region ch-gva-2 --name "wintersys-golden-20261227"

# Exoscale -> DigitalOcean
TransferSnapshot.sh --source exoscale --instance-id a1b2c3d4-... --instance-ip 198.51.100.20 \
  --target digitalocean --region lon1 --name "wintersys-golden-20261227"

# DigitalOcean -> Linode (or Linode -> Linode)
TransferSnapshot.sh --source digitalocean --instance-id 98765432 --instance-ip 192.0.2.30 \
  --target linode --region eu-west --name "wintersys-golden-20261227"


#In create server

  if [ "${BUILD_FROM_SNAPSHOT:-0}" -eq 1 ] && [ -n "${SNAPSHOT_NAME:-}" ]; then
	SERVER_IMAGE="$("${HOME}/utilities/snapshot/ResolveSnapshotImage.sh" \
		--provider "${CLOUDHOST}" \
		--name "${SNAPSHOT_NAME}" \
		--region "${REGION}" \
		--datastore-bucket "${DATASTORE_BUCKET}")" \
		|| { "${PRINTF:-printf}" "ERROR: Failed to resolve snapshot %s\n" "${SNAPSHOT_NAME}" >&2; exit 1; }
fi

