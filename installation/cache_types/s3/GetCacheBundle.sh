#!/bin/sh
#: Name:        GetCacheBundle.sh
#: Purpose:     Retrieves a cached .deb archive bundle from S3 software-cache.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
###################################################################################
set -e

BUNDLE_FILE="${1}"
DEST_DIR="${2}"

BUILD_HOME="$("${CAT:-/bin/cat}" /home/buildhome.dat 2>/dev/null || "${CAT:-/bin/cat}" /home/homedir.dat)"
DS_OPS="${BUILD_HOME}/services/datastore/operations"
[ -d "${DS_OPS}" ] || DS_OPS="${BUILD_HOME}/providerscripts/datastore"

"${DS_OPS}/GetFromDatastore.sh" "software-cache" "${BUNDLE_FILE}" "${DEST_DIR}" >/dev/null 2>&1
[ -f "${DEST_DIR}/${BUNDLE_FILE}" ]
