#!/bin/sh
#: Name:        linode.sh
#: Purpose:     Linode API v4 snapshot & image driver (Native Image + ephemeral exporter Nanode)
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     5.3

driver_check_dependencies() {
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
        TOKEN="$("${get_variable_value_script}" TOKEN)"
        [ -z "${LINODE_TOKEN:-}" ] && [ -n "${TOKEN:-}" ] && export LINODE_TOKEN="${TOKEN}"
        prompt_secret "LINODE_TOKEN" "Enter Linode API v4 Token"
        for CMD in curl jq ssh ssh-keyscan qemu-img openssl; do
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
        INST_REGION="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.region // empty')"
}

driver_export_qcow2() {
        L_ID="$1"
        _L_IP="$2"
        OUT_FILE="$3"
        TARGET_DISK_MB="${LINODE_SHRINK_DISK_MB:-10240}"
        EXPORTER_SSH_PORT="${SSH_PORT:-22}"

        AUTH="Authorization: Bearer ${LINODE_TOKEN}"
        BASE_URL="$(linode_api_url "/v4/linode/instances/${L_ID}")"

        [ -n "${INST_REGION:-}" ] || INST_REGION="$(curl -fsSL -H "${AUTH}" "${BASE_URL}" | jq -r '.region')"

        DISK_JSON="$(curl -fsSL -H "${AUTH}" "${BASE_URL}/disks" | jq -c '[.data[] | select(.filesystem != "swap")][0]')"
        DISK_ID="$("${PRINTF:-printf}" '%s' "${DISK_JSON}" | jq -r '.id // empty')"
        DISK_SIZE="$("${PRINTF:-printf}" '%s' "${DISK_JSON}" | jq -r '.size // 0')"
        [ -n "${DISK_ID}" ] && [ "${DISK_ID}" != "null" ] || die "Unable to find root disk ID for Linode ${L_ID}"

        TRIES=0
        while [ "${TRIES}" -lt 30 ]; do
                STATUS="$(curl -fsSL -H "${AUTH}" "${BASE_URL}" | jq -r '.status')"
                "${PRINTF:-printf}" "  [shutdown %d/30] Linode %s status: %s\n" "$((TRIES + 1))" "${L_ID}" "${STATUS}" >&2
                [ "${STATUS}" = "offline" ] && break
                [ "${TRIES}" -eq 0 ] && curl -fsSL -X POST -H "${AUTH}" "${BASE_URL}/shutdown" >/dev/null 2>&1 || true
                sleep 4
                TRIES=$((TRIES + 1))
        done
        [ "${STATUS}" = "offline" ] || die "Timed out waiting for Linode ${L_ID} to power off"

        if [ "${DISK_SIZE}" -gt "${TARGET_DISK_MB}" ] 2>/dev/null; then
                log "Shrinking Linode root disk ${DISK_ID} from ${DISK_SIZE} MB to ${TARGET_DISK_MB} MB"
                curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" \
                        -d "{\"size\":${TARGET_DISK_MB}}" \
                        "${BASE_URL}/disks/${DISK_ID}/resize" >/dev/null || die "Failed to initiate Linode disk shrink"

                TRIES=0
                while [ "${TRIES}" -lt 60 ]; do
                        sleep 5
                        TRIES=$((TRIES + 1))
                        D_STATUS="$(curl -fsSL -H "${AUTH}" "${BASE_URL}/disks/${DISK_ID}" | jq -r '.status')"
                        "${PRINTF:-printf}" "  [resize %d/60] Disk %s status: %s\n" "${TRIES}" "${DISK_ID}" "${D_STATUS}" >&2
                        [ "${D_STATUS}" = "ready" ] && break
                done
                [ "${TRIES}" -lt 60 ] || die "Timed out waiting for Linode disk ${DISK_ID} shrink"
        fi

        IMG_LABEL="$(basename "${OUT_FILE%.qcow2}")-$$"
        log "Creating native Linode Image '${IMG_LABEL}' from disk ${DISK_ID}"
        IMG_RESP="$(curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" \
                -d "{\"disk_id\":${DISK_ID},\"label\":\"${IMG_LABEL}\",\"description\":\"Wintersys ADT golden snapshot\",\"cloud_init\":true}" \
                "$(linode_api_url "/v4/images")")" || die "Failed to create Linode image from disk ${DISK_ID}"

        IMG_ID="$("${PRINTF:-printf}" '%s' "${IMG_RESP}" | jq -r '.id // empty')"
        [ -n "${IMG_ID}" ] && [ "${IMG_ID}" != "null" ] || die "Missing image ID in Linode response"

        TRIES=0
        while [ "${TRIES}" -lt 120 ]; do
                sleep 5
                TRIES=$((TRIES + 1))
                IMG_STATUS="$(curl -fsSL -H "${AUTH}" "$(linode_api_url "/v4/images/${IMG_ID}")" | jq -r '.status')"
                "${PRINTF:-printf}" "  [image %d/120] Linode Image %s status: %s\n" "${TRIES}" "${IMG_ID}" "${IMG_STATUS}" >&2
                [ "${IMG_STATUS}" = "available" ] && break
        done
        [ "${IMG_STATUS}" = "available" ] || die "Timed out waiting for Linode image ${IMG_ID}"

        PUB_KEY="$("${CAT:-cat}" "${ADT_SSH_KEY}.pub")"
        RAND_PASS="$(openssl rand -base64 24)Aa1!"
        HELPER_LABEL="wintersys-snap-helper-$$"
        HELPER_PAYLOAD="$(jq -n \
                --arg region "${INST_REGION}" \
                --arg image "${IMG_ID}" \
                --arg label "${HELPER_LABEL}" \
                --arg pubkey "${PUB_KEY}" \
                --arg root_pass "${RAND_PASS}" \
                '{type:"g6-nanode-1", region:$region, image:$image, label:$label, root_pass:$root_pass, authorized_keys:[$pubkey], booted:true}')"

        log "Booting ephemeral exporter Nanode '${HELPER_LABEL}' from ${IMG_ID} in ${INST_REGION}"
        HELPER_RESP="$(curl -fsSL -X POST -H "${AUTH}" -H "Content-Type: application/json" \
                -d "${HELPER_PAYLOAD}" "$(linode_api_url "/v4/linode/instances")")" \
                || { curl -fsSL -X DELETE -H "${AUTH}" "$(linode_api_url "/v4/images/${IMG_ID}")" >/dev/null 2>&1 || true; die "Failed to boot exporter Nanode"; }

        HELPER_ID="$("${PRINTF:-printf}" '%s' "${HELPER_RESP}" | jq -r '.id')"
        HELPER_IP="$("${PRINTF:-printf}" '%s' "${HELPER_RESP}" | jq -r '.ipv4[0]')"

        cleanup_linode_temp() {
                [ -n "${HELPER_ID:-}" ] && curl -fsSL -X DELETE -H "${AUTH}" "$(linode_api_url "/v4/linode/instances/${HELPER_ID}")" >/dev/null 2>&1 || true
                [ -n "${IMG_ID:-}" ]    && curl -fsSL -X DELETE -H "${AUTH}" "$(linode_api_url "/v4/images/${IMG_ID}")" >/dev/null 2>&1 || true
        }

        TRIES=0
        SSH_READY=0
        while [ "${TRIES}" -lt 60 ]; do
                sleep 5
                TRIES=$((TRIES + 1))
                H_STATUS="$(curl -fsSL -H "${AUTH}" "$(linode_api_url "/v4/linode/instances/${HELPER_ID}")" | jq -r '.status')"
                if ssh-keyscan -p "${EXPORTER_SSH_PORT}" -T 3 "${HELPER_IP}" >/dev/null 2>&1; then
                        "${PRINTF:-printf}" "  [exporter %d/60] Nanode %s status=%s, SSH port %s=OPEN\n" "${TRIES}" "${HELPER_IP}" "${H_STATUS}" "${EXPORTER_SSH_PORT}" >&2
                        SSH_READY=1
                        break
                fi
                "${PRINTF:-printf}" "  [exporter %d/60] Nanode %s status=%s, waiting for SSH port %s...\n" "${TRIES}" "${HELPER_IP}" "${H_STATUS}" "${EXPORTER_SSH_PORT}" >&2
        done

        if [ "${SSH_READY}" -ne 1 ]; then
                cleanup_linode_temp
                die "Timed out waiting for exporter Nanode SSH on ${HELPER_IP}:${EXPORTER_SSH_PORT}"
        fi

        log "Streaming /dev/sda from ${HELPER_IP}:${EXPORTER_SSH_PORT} into compressed QCOW2"
        if ! ssh -i "${ADT_SSH_KEY}" -p "${EXPORTER_SSH_PORT}" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes \
                "root@${HELPER_IP}" "sync && echo 1 > /proc/sys/kernel/sysrq && echo u > /proc/sysrq-trigger && sleep 1 && dd if=/dev/sda bs=4M status=none" \
                | qemu-img convert -p -m 8 -W -f raw -O qcow2 -c /dev/stdin "${OUT_FILE}"; then
                cleanup_linode_temp
                die "Failed to stream and convert Linode disk"
        fi

        log "Cleaning up ephemeral exporter Nanode (${HELPER_ID}) and temporary image (${IMG_ID})"
        cleanup_linode_temp
}





