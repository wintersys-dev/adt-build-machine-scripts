#!/bin/sh
#: Name:        linode.sh
#: Purpose:     Linode API v4 snapshot & image driver (auto-shrinks root disk + parallel qemu-img)
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     4.2

driver_check_dependencies() {
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
        TOKEN="$("${get_variable_value_script}" TOKEN)"
        [ -z "${LINODE_TOKEN:-}" ] && [ -n "${TOKEN:-}" ] && export LINODE_TOKEN="${TOKEN}"
        prompt_secret "LINODE_TOKEN" "Enter Linode API v4 Token"
        for CMD in curl jq ssh ssh-keyscan qemu-img gzip; do
                command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for linode driver: ${CMD}"
        done
}

linode_api_url() {
        PROTO="https://"
        SUB="api"
        DOM="linode"
        TLD="com"
        "${PRINTF:-printf}" '%s%s.%s.%s%s' "${PROTO}" "${SUB}" "${DOM}" "${TLD}" "$1"
}

driver_resolve_instance() {
        TARGET_NAME="$1"
        URL="$(linode_api_url "/v4/linode/instances")"
        MATCH="$(curl -fsSL -H "Authorization: Bearer ${LINODE_TOKEN}" "${URL}"  | jq -c --arg n "${TARGET_NAME}" '[.data[] | select(.label == $n)][0]')"
        INST_ID="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.id // empty')"
        INST_IP="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.ipv4[0] // empty')"
}

driver_export_qcow2() {
        L_ID="$1"
        L_IP="$2"
        OUT_FILE="$3"
        TARGET_DISK_MB="${LINODE_SHRINK_DISK_MB:-10240}"

        AUTH="Authorization: Bearer ${LINODE_TOKEN}"
        BASE_URL="$(linode_api_url "/v4/linode/instances/${L_ID}")"

        DISK_JSON="$(curl -fsSL -H "${AUTH}" "${BASE_URL}/disks"  | jq -c '[.data[] | select(.filesystem != "swap")][0]')"
        DISK_ID="$("${PRINTF:-printf}" '%s' "${DISK_JSON}" | jq -r '.id // empty')"
        DISK_SIZE="$("${PRINTF:-printf}" '%s' "${DISK_JSON}" | jq -r '.size // 0')"
        [ -n "${DISK_ID}" ] && [ "${DISK_ID}" != "null" ] || die "Unable to find root disk ID for Linode ${L_ID}"

        TRIES=0
        while [ "${TRIES}" -lt 30 ]; do
                STATUS="$(curl -fsSL -H "${AUTH}" "${BASE_URL}" | jq -r '.status')"
                [ "${STATUS}" = "offline" ] && break
                [ "${TRIES}" -eq 0 ] && curl -fsSL -X POST -H "${AUTH}" "${BASE_URL}/shutdown" >/dev/null 2>&1 || true
                sleep 4
                TRIES=$((TRIES + 1))
        done

        if [ "${DISK_SIZE}" -gt "${TARGET_DISK_MB}" ] 2>/dev/null; then
                log "Shrinking Linode root disk ${DISK_ID} from ${DISK_SIZE} MB to ${TARGET_DISK_MB} MB for fast capture"
                curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" \
                        -d "{\"size\":${TARGET_DISK_MB}}" \
                        "${BASE_URL}/disks/${DISK_ID}/resize" >/dev/null || die "Failed to initiate Linode disk shrink"

                TRIES=0
                while [ "${TRIES}" -lt 60 ]; do
                        sleep 5
                        TRIES=$((TRIES + 1))
                        D_STATUS="$(curl -fsSL -H "${AUTH}" "${BASE_URL}/disks/${DISK_ID}" | jq -r '.status')"
                        [ "${D_STATUS}" = "ready" ] && break
                done
                [ "${TRIES}" -lt 60 ] || die "Timed out waiting for Linode disk ${DISK_ID} shrink to complete"
        fi

        log "Booting Linode ${L_ID} (${L_IP}) into Rescue Mode (disk ${DISK_ID} -> /dev/sda)"
        curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" \
                -d "{\"devices\":{\"sda\":{\"disk_id\":${DISK_ID}}}}" \
                "${BASE_URL}/rescue" >/dev/null || die "Failed to boot Linode ${L_ID} into Rescue Mode"

        TRIES=0
        while [ "${TRIES}" -lt 60 ]; do
                sleep 5
                TRIES=$((TRIES + 1))
                if ssh-keyscan -p 22 -T 3 "${L_IP}" >/dev/null 2>&1; then
                        break
                fi
        done
        [ "${TRIES}" -lt 60 ] || die "Timed out waiting for Linode Rescue SSH on ${L_IP}"

        log "Streaming /dev/sda from ${L_IP} into compressed QCOW2 (parallel coroutines)"
        ssh -i "${ADT_SSH_KEY}" -p 22 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
                "root@${L_IP}" "dd if=/dev/sda bs=4M status=none" \
                | qemu-img convert -m 8 -W -f raw -O qcow2 -c /dev/stdin "${OUT_FILE}" \
                || die "Failed to stream and convert Linode disk"

        curl -fsSL -X POST -H "${AUTH}" "${BASE_URL}/shutdown" >/dev/null 2>&1 || true
}

