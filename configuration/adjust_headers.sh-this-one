#!/bin/sh
# Recursively lists .sh files missing the exact GPL + separator bar sequence

TARGET_DIR="${1:-.}"

/usr/bin/find "${TARGET_DIR}" -path '*/.git' -prune -o -type f -name '*.sh' -print | while IFS= read -r file_path
do
        /usr/bin/awk '
                BEGIN { found = 0 }
                prev == "# along with The Agile Deployment Toolkit.  If not, see <http://gnu.org>." && $0 ~ /^#{40,}$/ {
                        found = 1
                        exit
                }
                { prev = $0 }
                END {
                        if (!found) {
                                print FILENAME
                        }
                }
        ' "${file_path}"
done
