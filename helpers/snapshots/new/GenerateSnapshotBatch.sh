#!/bin/sh
#: Name:        GenerateSnapshotBatch.sh
#: Purpose:     Reads manifests/snapshots.manifest and executes GenerateSnapshot.sh
#:              for all configured Wintersys ADT machine roles (or a filtered --role).
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     1.0
#:
#: Usage:       GenerateSnapshotBatch.sh [--manifest PATH] [--role ROLE] [--out-dir DIR] [--continue-on-error]
set -eu
umask 022

if [ -r /home/homedir.dat ]; then
	HOME="$("${CAT:-cat}" /home/homedir.dat)"
	[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"
elif [ -r /home/buildhome.dat ]; then
	HOME="$("${CAT:-cat}" /home/buildhome.dat)"
	[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"
else
	HOME="/root"
fi

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
GENERATE_SCRIPT="${SCRIPT_DIR}/GenerateSnapshot.sh"
MANIFEST_FILE="${SCRIPT_DIR}/manifests/snapshots.manifest"
OUT_DIR="/var/tmp/wintersys-snapshots"
FILTER_ROLE=""
CONTINUE_ON_ERROR=0
DATE_TAG="$(date -u +%Y%m%d)"

die() { "${PRINTF:-printf}" "ERROR: %s\n" "$*" >&2; exit 1; }
log() { "${PRINTF:-printf}" "\n========================================\n==> %s\n========================================\n" "$*"; }

while [ "$#" -gt 0 ]; do
	case "$1" in
		--manifest)          [ "$#" -ge 2 ] || die "Missing manifest"; MANIFEST_FILE="$2"; shift 2 ;;
		--role)              [ "$#" -ge 2 ] || die "Missing role"; FILTER_ROLE="$2"; shift 2 ;;
		--out-dir)           [ "$#" -ge 2 ] || die "Missing out-dir"; OUT_DIR="$2"; shift 2 ;;
		--continue-on-error) CONTINUE_ON_ERROR=1; shift 1 ;;
		*)                   die "Unknown argument: $1" ;;
	esac
done

[ -x "${GENERATE_SCRIPT}" ] || die "Missing executable generator script: ${GENERATE_SCRIPT}"
[ -r "${MANIFEST_FILE}" ] || die "Manifest file not found: ${MANIFEST_FILE}"
"${MKDIR:-mkdir}" -p "${OUT_DIR}"

TOTAL=0
SUCCEEDED=0
FAILED=0

while IFS= read -r LINE || [ -n "${LINE}" ]; do
	LINE="$("${PRINTF:-printf}" '%s' "${LINE}" | "${SED:-sed}" -e 's/[[:space:]]*#.*$//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
	[ -n "${LINE}" ] || continue

	ROLE="$("${PRINTF:-printf}" '%s' "${LINE}" | "${AWK:-awk}" -F'|' '{print $1}')"
	PROVIDER="$("${PRINTF:-printf}" '%s' "${LINE}" | "${AWK:-awk}" -F'|' '{print $2}')"
	MACHINE_NAME="$("${PRINTF:-printf}" '%s' "${LINE}" | "${AWK:-awk}" -F'|' '{print $3}')"
	REGION="$("${PRINTF:-printf}" '%s' "${LINE}" | "${AWK:-awk}" -F'|' '{print $4}')"
	RAW_OUT="$("${PRINTF:-printf}" '%s' "${LINE}" | "${AWK:-awk}" -F'|' '{print $5}')"
	SKIP_GEN="$("${PRINTF:-printf}" '%s' "${LINE}" | "${AWK:-awk}" -F'|' '{print $6}')"

	[ -n "${FILTER_ROLE}" ] && [ "${ROLE}" != "${FILTER_ROLE}" ] && continue
	[ -n "${PROVIDER}" ] && [ -n "${MACHINE_NAME}" ] || die "Malformed manifest entry: ${LINE}"

	OUT_PATH="$("${PRINTF:-printf}" '%s' "${RAW_OUT}" \

		| "${SED:-sed}" -e "s|\${OUT_DIR}|${OUT_DIR}|g" -e "s|\${DATE_TAG}|${DATE_TAG}|g")"
	[ -n "${OUT_PATH}" ] || OUT_PATH="${OUT_DIR}/wintersys-adt-${ROLE}-${DATE_TAG}.qcow2"

	SKIP_FLAG=""
	[ "${SKIP_GEN:-0}" = "1" ] && SKIP_FLAG="--skip-generalise"

	TOTAL=$((TOTAL + 1))
	log "Batch [${TOTAL}] Role: ${ROLE} | Provider: ${PROVIDER} | Machine: ${MACHINE_NAME}"

	# shellcheck disable=SC2086
	if "${GENERATE_SCRIPT}" \
		--provider "${PROVIDER}" \
		--name "${MACHINE_NAME}" \
		--region "${REGION:-ch-gva-2}" \
		--out "${OUT_PATH}" \
		${SKIP_FLAG}; then
		SUCCEEDED=$((SUCCEEDED + 1))
	else
		FAILED=$((FAILED + 1))
		"${PRINTF:-printf}" "WARNING: Snapshot failed for role '%s' (%s)\n" "${ROLE}" "${MACHINE_NAME}" >&2
		[ "${CONTINUE_ON_ERROR}" -eq 1 ] || die "Batch aborted due to failure on role '${ROLE}'"
	fi
done < "${MANIFEST_FILE}"

[ "${TOTAL}" -gt 0 ] || die "No matching entries found in ${MANIFEST_FILE}"

log "Snapshot Batch Summary: ${SUCCEEDED}/${TOTAL} succeeded, ${FAILED} failed (Output: ${OUT_DIR})"
[ "${FAILED}" -eq 0 ] || exit 1
