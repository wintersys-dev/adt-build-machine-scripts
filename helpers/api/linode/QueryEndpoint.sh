#!/bin/sh
#: Name:        QueryEndpoint.sh
#: Purpose:     Wintersys Agile Deployment Toolkit script (QueryEndpoint.sh).
#: Author:      Peter Winter
#: Date:        16/12/2026
#: Version:     1.0
#:
#: Usage:       QueryEndpoint.sh [options]
#:              QueryEndpoint.sh [-h|--help]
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
if [ -r /home/buildhome.dat ]
then
	BUILD_HOME="$(cat /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"

	if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
	then
		"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
		exit 0
	fi

fi

if [ -z "${TOKEN}" ]
then
	echo "Error: TOKEN variable is empty." >&2
	exit 1
fi

# 2. Execute the fetch, appending the HTTP code on a new trailing line
# Note: we REMOVED '-f' so we can capture the body payload on 4xx/5xx errors
raw_output=$(printf "header = \"Authorization: Bearer %s\"\n" "${TOKEN}" | \
curl -m 10 -s -S -K - "https://linode.com" \
-w "\n%{http_code}")

# 3. Check curl's exit code for protocol or network layer drops
if [ $? -ne 0 ]
then
	echo "Critical: Network connection or curl execution failed entirely." >&2
	exit 1
fi

# 4. Extract the HTTP Status Code (the last line) and the API response Body (everything else)
http_status=$(echo "$raw_output" | tail -n 1)
response_body=$(echo "$raw_output" | sed '$d')

# 5. Evaluate the HTTP response classes
if [ "$http_status" -ne 200 ]
then
	echo "API Error: Received HTTP status code ${http_status}" >&2
	echo "Server Error Body: ${response_body}" >&2

	# Take specific actions based on the response status code
	case "$http_status" in
		401|403) echo "Authentication issue: Verify your TOKEN validity." >&2 ;;
		429)     echo "Rate limited: Backing off before retrying..." >&2 ;;
		500|503) echo "Linode API side breakdown. Try again later." >&2 ;;
	esac
	exit 1
fi

# 6. Proceed safely with valid payload processing
if ! echo "$response_body" | jq empty 2>/dev/null
then
	echo "Error: HTTP status was 200, but data stream payload is corrupted JSON." >&2
	exit 1
fi

echo "Success! Processing instances list..."
