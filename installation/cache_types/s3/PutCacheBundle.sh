#!/bin/sh
#: Name:        PutCacheBundle.sh
#: Purpose:     Uploads a packaged .deb archive bundle to S3 software-cache.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
###################################################################################
set -e

SOURCE_FILE="${1}"

BUILD_HOME="$("${CAT:-/bin/cat}" /home/buildhome.dat 2>/dev/null || "${CAT:-/bin/cat}" /home/homedir.dat)"
DS_OPS="${BUILD_HOME}/services/datastore/operations"
[ -d "${DS_OPS}" ] || DS_OPS="${BUILD_HOME}/providerscripts/datastore"

"${DS_OPS}/PutToDatastore.sh" "software-cache" "${SOURCE_FILE}" root distributed yes
