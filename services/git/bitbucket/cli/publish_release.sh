#!/bin/sh
#: Name:        publish_release.sh
#: Purpose:     Publishes a release asset to Bitbucket Downloads (delegates to API worker).
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     1.0
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
exec "${SCRIPT_DIR}/../api/publish_release.sh" "$@"
