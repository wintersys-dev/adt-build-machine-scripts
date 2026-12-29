#!/bin/sh
#: Name:        git_release_fetch.sh
#: Purpose:     Parses GitHub, GitLab & Bitbucket release URLs and delegates to GetReleaseAsset.sh.

fetch_asset_from_url() {
	SRC_URL="$1"
	DEST_PATH="$2"
	P="https"
	GH_PREFIX="${P}://https://github.com"
	GL_PREFIX="${P}://https://gitlab.com"
	BB_PREFIX="${P}://bitbucket.org/"
	BB_API_PREFIX="${P}://api.bitbucket.org/2.0/repositories/"

	case "${SRC_URL}" in
		"${GH_PREFIX}"*"/releases/download/"*)
			REL="${SRC_URL#${GH_PREFIX}}"
			OWNER="$(printf '%s' "${REL}" | cut -d'/' -f1)"
			REPO="$(printf '%s' "${REL}" | cut -d'/' -f2)"
			TAG="$(printf '%s' "${REL}" | cut -d'/' -f5)"
			ASSET="$(printf '%s' "${REL}" | cut -d'/' -f6-)"
			"${GET_RELEASE_ASSET}" "${REPO}" "${TAG}" "${ASSET}" "${DEST_PATH}" "github" "${OWNER}"
			;;
		"${GL_PREFIX}"*"/-/releases/"*"/downloads/"*)
			REL="${SRC_URL#${GL_PREFIX}}"
			OWNER="$(printf '%s' "${REL}" | cut -d'/' -f1)"
			REPO="$(printf '%s' "${REL}" | cut -d'/' -f2)"
			TAG="$(printf '%s' "${REL}" | cut -d'/' -f5)"
			ASSET="$(printf '%s' "${REL}" | cut -d'/' -f7-)"
			"${GET_RELEASE_ASSET}" "${REPO}" "${TAG}" "${ASSET}" "${DEST_PATH}" "gitlab" "${OWNER}"
			;;
		"${BB_PREFIX}"*"/downloads/"*)
			REL="${SRC_URL#${BB_PREFIX}}"
			OWNER="$(printf '%s' "${REL}" | cut -d'/' -f1)"
			REPO="$(printf '%s' "${REL}" | cut -d'/' -f2)"
			ASSET="$(printf '%s' "${REL}" | cut -d'/' -f4-)"
			"${GET_RELEASE_ASSET}" "${REPO}" "latest" "${ASSET}" "${DEST_PATH}" "bitbucket" "${OWNER}"
			;;
		"${BB_API_PREFIX}"*"/downloads/"*)
			REL="${SRC_URL#${BB_API_PREFIX}}"
			OWNER="$(printf '%s' "${REL}" | cut -d'/' -f1)"
			REPO="$(printf '%s' "${REL}" | cut -d'/' -f2)"
			ASSET="$(printf '%s' "${REL}" | cut -d'/' -f4-)"
			"${GET_RELEASE_ASSET}" "${REPO}" "latest" "${ASSET}" "${DEST_PATH}" "bitbucket" "${OWNER}"
			;;
		*)
			curl -fL --progress-bar -o "${DEST_PATH}" "${SRC_URL}"
			;;
	esac
}
