#!/bin/sh
#: Name:        InstallLinodeCLI.sh
#: Purpose:     This script will install the linode cli
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       InstallLinodeCLI.sh [options]
#:              InstallLinodeCLI.sh [-h|--help]
###################################################################################
# License Agreement:
# This file is part of The Wintersys Agile Deployment Toolkit.
# The Agile Deployment Toolkit is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
# The Agile Deployment Toolkit is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
# You should have received a copy of the GNU General Public License
# along with The Agile Deployment Toolkit.  If not, see <http://gnu.org>.
############################################################################
set -e

BUILD_HOME="$(cat /home/buildhome.dat)"
[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]; then
        "${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
        exit 0
fi

VENV_DIR="${BUILD_HOME}/runtime/linode-env"

if [ ! -d "${VENV_DIR}" ]; then
        "${MKDIR}" -p "${VENV_DIR}"
fi

#"${BUILD_HOME}/installation/nala_wrapper.sh" install python3 python3-venv python3-pip -y
"${PYTHON3}" -m venv "${VENV_DIR}"

"${VENV_DIR}/bin/python" -m pip install --upgrade pip
"${VENV_DIR}/bin/python" -m pip install linode-cli boto3

cat <<EOF > /usr/local/bin/linode-cli
#!/bin/sh
exec "${VENV_DIR}/bin/linode-cli" "\$@"
EOF

"${CHOWN}" root:root /usr/local/bin/linode-cli
"${CHMOD}" 755 /usr/local/bin/linode-cli
