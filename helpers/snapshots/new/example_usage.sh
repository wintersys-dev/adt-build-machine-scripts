# Generate snapshots for ALL machine roles defined in snapshots.manifest
${HOME}/utilities/snapshot/GenerateSnapshotBatch.sh --out-dir /var/tmp/releases

# Generate ONLY the database golden snapshot
${HOME}/utilities/snapshot/GenerateSnapshotBatch.sh --role database --out-dir /var/tmp/releases
