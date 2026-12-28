#!/bin/sh
#: Name:        PublishRelease.sh
#: Purpose:     3-tier dispatcher to create/update a Git Release and upload golden snapshot
#:              assets (.qcow2, .qcow2.sha256, .manifest) across GitHub, GitLab & Bitbucket.
#:              Auto-loads CONFIGURATION_REPOSITORY_* provider, owner, and token via GetVariableValue.sh.
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     1.3
#:
#: Usage:       PublishRelease.sh --repo REPO --tag TAG [--provider PROVIDER] [--owner OWNER] [--mode api|cli] [--title TITLE] [--notes-file PATH] --asset FILE [--asset FILE...]
set -e
umask 022

if [ -r /home/buildhome.dat ]; then
	BUILD_HOME="$("${CAT:-cat}" /home/buildhome.dat)"
	[ -r "${BUILD_HOME}/helpers/services/Environment.sh" ] && . "${BUILD_HOME}/helpers/services/Environment.sh"
else
	BUILD_HOME="/root"
fi

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
GET_VAR_SCRIPT="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

GIT_PROVIDER=""
GIT_MODE="api"
GIT_OWNER=""
GIT_REPO=""
RELEASE_TAG=""
RELEASE_TITLE=""
NOTES_FILE=""
ASSETS=""

die() { "${PRINTF:-printf}" "ERROR: %s\n" "$*" >&2; exit 1; }
log() { "${PRINTF:-printf}" "\n==> %s\n" "$*"; }

while [ "$#" -gt 0 ]; do
	case "$1" in
		--provider)   [ "$#" -ge 2 ] || die "Missing provider"; GIT_PROVIDER="$2"; shift 2 ;;
		--mode)       [ "$#" -ge 2 ] || die "Missing mode"; GIT_MODE="$2"; shift 2 ;;
		--owner)      [ "$#" -ge 2 ] || die "Missing owner"; GIT_OWNER="$2"; shift 2 ;;
		--repo)       [ "$#" -ge 2 ] || die "Missing repo"; GIT_REPO="$2"; shift 2 ;;
		--tag)        [ "$#" -ge 2 ] || die "Missing tag"; RELEASE_TAG="$2"; shift 2 ;;
		--title)      [ "$#" -ge 2 ] || die "Missing title"; RELEASE_TITLE="$2"; shift 2 ;;
		--notes-file) [ "$#" -ge 2 ] || die "Missing notes-file"; NOTES_FILE="$2"; shift 2 ;;
		--asset)      [ "$#" -ge 2 ] || die "Missing asset"; [ -r "$2" ] || die "Asset not readable: $2"; ASSETS="${ASSETS}${ASSETS:+|}$2"; shift 2 ;;
		*)            die "Unknown argument: $1" ;;
	esac
done

# Auto-resolve CONFIGURATION_REPOSITORY_* values via GetVariableValue.sh when omitted
if [ -x "${GET_VAR_SCRIPT}" ]; then
	[ -n "${GIT_PROVIDER}" ] || GIT_PROVIDER="$("${GET_VAR_SCRIPT}" CONFIGURATION_REPOSITORY_PROVIDER 2>/dev/null || "${GET_VAR_SCRIPT}" INFRASTRUCTURE_REPOSITORY_PROVIDER 2>/dev/null || true)"
	[ -n "${GIT_OWNER}" ]    || GIT_OWNER="$("${GET_VAR_SCRIPT}" CONFIGURATION_REPOSITORY_OWNER 2>/dev/null || "${GET_VAR_SCRIPT}" INFRASTRUCTURE_REPOSITORY_OWNER 2>/dev/null || true)"
fi
[ -n "${GIT_PROVIDER}" ] || GIT_PROVIDER="github"

[ -n "${GIT_PROVIDER}" ] && [ -n "${GIT_OWNER}" ] && [ -n "${GIT_REPO}" ] && [ -n "${RELEASE_TAG}" ] \
	|| die "--repo and --tag are required (and --owner if CONFIGURATION_REPOSITORY_OWNER is unset)"
[ -n "${ASSETS}" ] || die "At least one --asset FILE is required"
[ -n "${RELEASE_TITLE}" ] || RELEASE_TITLE="${RELEASE_TAG}"

if [ -n "${NOTES_FILE}" ]; then
	[ -r "${NOTES_FILE}" ] || die "Notes file not readable: ${NOTES_FILE}"
fi

WORKER="${SCRIPT_DIR}/${GIT_PROVIDER}/${GIT_MODE}/publish_release.sh"
[ -r "${WORKER}" ] || die "Release worker not found: ${WORKER}"

if [ -z "${GITHUB_TOKEN:-}" ] && [ -z "${GITLAB_TOKEN:-}" ] && [ -z "${BITBUCKET_TOKEN:-}" ]; then
	if [ -x "${GET_VAR_SCRIPT}" ]; then
		SAVED_GIT_TOKEN="$("${GET_VAR_SCRIPT}" CONFIGURATION_REPOSITORY_TOKEN 2>/dev/null || "${GET_VAR_SCRIPT}" GIT_PERSONAL_ACCESS_TOKEN 2>/dev/null || "${GET_VAR_SCRIPT}" INFRASTRUCTURE_REPOSITORY_TOKEN 2>/dev/null || true)"
		case "${GIT_PROVIDER}" in
			github)    [ -n "${SAVED_GIT_TOKEN}" ] && export GITHUB_TOKEN="${SAVED_GIT_TOKEN}" ;;
			gitlab)    [ -n "${SAVED_GIT_TOKEN}" ] && export GITLAB_TOKEN="${SAVED_GIT_TOKEN}" ;;
			bitbucket) [ -n "${SAVED_GIT_TOKEN}" ] && export BITBUCKET_TOKEN="${SAVED_GIT_TOKEN}" ;;
		esac
	fi
fi

export GIT_PROVIDER GIT_MODE GIT_OWNER GIT_REPO RELEASE_TAG RELEASE_TITLE NOTES_FILE ASSETS
. "${WORKER}"
publish_release_main
