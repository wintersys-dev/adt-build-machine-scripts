#!/bin/sh
#: Name:        InitCache.sh
#: Purpose:     Mounts the S3 software-cache datastore for nala_wrapper.sh.
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
###################################################################################
set -e

BUILD_HOME="$("${CAT:-/bin/cat}" /home/buildhome.dat 2>/dev/null || "${CAT:-/bin/cat}" /home/homedir.dat)"
DS_OPS="${BUILD_HOME}/services/datastore/operations"
[ -d "${DS_OPS}" ] || DS_OPS="${BUILD_HOME}/providerscripts/datastore"

[ -x "${DS_OPS}/MountDatastore.sh" ] && "${DS_OPS}/MountDatastore.sh" "software-cache" distributed >/dev/null 2>&1 || true
