#!/bin/sh
#: Name:        git_release_fetch.sh
#: Purpose:     Parses GitHub, GitLab & Bitbucket release URLs and delegates to GetReleaseAsset.sh.

fetch_asset_from_url() {
        SRC_URL="$1"
        DEST_PATH="$2"
        NO_SCHEME="${SRC_URL#*://}"
        HOST="${NO_SCHEME%%/*}"
        PATH_PART="${NO_SCHEME#*/}"

        case "${HOST}" in
                github.com)
                        OWNER="$(printf '%s' "${PATH_PART}" | cut -d'/' -f1)"
                        REPO="$(printf '%s' "${PATH_PART}" | cut -d'/' -f2)"
                        TAG="$(printf '%s' "${PATH_PART}" | cut -d'/' -f5)"
                        ASSET="$(printf '%s' "${PATH_PART}" | cut -d'/' -f6-)"
                        "${GET_RELEASE_ASSET}" "${REPO}" "${TAG}" "${ASSET}" "${DEST_PATH}" "github" "${OWNER}"
                        ;;
                gitlab.com)
                        OWNER="$(printf '%s' "${PATH_PART}" | cut -d'/' -f1)"
                        REPO="$(printf '%s' "${PATH_PART}" | cut -d'/' -f2)"
                        TAG="$(printf '%s' "${PATH_PART}" | cut -d'/' -f5)"
                        ASSET="$(printf '%s' "${PATH_PART}" | cut -d'/' -f7-)"
                        "${GET_RELEASE_ASSET}" "${REPO}" "${TAG}" "${ASSET}" "${DEST_PATH}" "gitlab" "${OWNER}"
                        ;;
                bitbucket.org)
                        OWNER="$(printf '%s' "${PATH_PART}" | cut -d'/' -f1)"
                        REPO="$(printf '%s' "${PATH_PART}" | cut -d'/' -f2)"
                        ASSET="$(printf '%s' "${PATH_PART}" | cut -d'/' -f4-)"
                        "${GET_RELEASE_ASSET}" "${REPO}" "latest" "${ASSET}" "${DEST_PATH}" "bitbucket" "${OWNER}"
                        ;;
                api.bitbucket.org)
                        OWNER="$(printf '%s' "${PATH_PART}" | cut -d'/' -f3)"
                        REPO="$(printf '%s' "${PATH_PART}" | cut -d'/' -f4)"
                        ASSET="$(printf '%s' "${PATH_PART}" | cut -d'/' -f6-)"
                        "${GET_RELEASE_ASSET}" "${REPO}" "latest" "${ASSET}" "${DEST_PATH}" "bitbucket" "${OWNER}"
                        ;;
                *)
                        curl -fL --progress-bar -o "${DEST_PATH}" "${SRC_URL}"
                        ;;
        esac
}
