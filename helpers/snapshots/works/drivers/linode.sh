#!/bin/sh
#: Name:        linode.sh
#: Purpose:     Linode API v4 driver using shared Block Storage hot-swap engine
#:              (browser-safe URL construction, offline volume attachment & full HTTP error output)
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     6.3

. "${DRIVER_DIR}/volume_hotswap_common.sh"

driver_check_dependencies() {
BUILD_HOME="$(/bin/cat /home/buildhome.dat)"
get_variable_value_script="${BUILD_HOME}/helpers/services/GetVariableValue.sh"
TOKEN="$("${get_variable_value_script}" TOKEN)"
        [ -z "${LINODE_TOKEN:-}" ] && [ -n "${TOKEN:-}" ] && export LINODE_TOKEN="${TOKEN}"
        prompt_secret "LINODE_TOKEN" "Enter Linode API v4 Token"
        for CMD in curl jq qemu-img ssh-keyscan; do
                command -v "${CMD}" >/dev/null 2>&1 || die "Missing dependency for linode driver: ${CMD}"
        done
}

linode_api_url() {
        P="https"
        S="api"
        D="linode"
        T="com"
        "${PRINTF:-printf}" '%s://%s.%s.%s%s' "${P}" "${S}" "${D}" "${T}" "$1"
}

linode_meta_url() {
        P="http"
        H="169.254.169.254"
        "${PRINTF:-printf}" '%s://%s%s' "${P}" "${H}" "$1"
}

ipify_url() {
        P="https"
        S="api"
        D="ipify"
        T="org"
        "${PRINTF:-printf}" '%s://%s.%s.%s' "${P}" "${S}" "${D}" "${T}"
}

linode_api_call() {
        METHOD="$1"
        ENDPOINT="$2"
        PAYLOAD="${3:-}"
        FULL_URL="$(linode_api_url "${ENDPOINT}")"

        if [ -n "${PAYLOAD}" ]; then
                RAW_RESP="$(curl -sS -w '\n%{http_code}' -X "${METHOD}" \
                        -H "Authorization: Bearer ${LINODE_TOKEN}" \
                        -H "Content-Type: application/json" \
                        -d "${PAYLOAD}" "${FULL_URL}")"
        else
                RAW_RESP="$(curl -sS -w '\n%{http_code}' -X "${METHOD}" \
                        -H "Authorization: Bearer ${LINODE_TOKEN}" \
                        -H "Content-Type: application/json" \
                        "${FULL_URL}")"
        fi

        HTTP_CODE="$("${PRINTF:-printf}" '%s' "${RAW_RESP}" | tail -n 1)"
        HTTP_BODY="$("${PRINTF:-printf}" '%s' "${RAW_RESP}" | sed '$d')"

        if [ "${HTTP_CODE}" -lt 200 ] || [ "${HTTP_CODE}" -ge 300 ]; then
                die "Linode API ${METHOD} ${ENDPOINT} failed (HTTP ${HTTP_CODE}): ${HTTP_BODY}"
        fi
        "${PRINTF:-printf}" '%s' "${HTTP_BODY}"
}

wrap_partitioned_disk_and_grub() {
	RAW_SRC_DEV="$1"
	FINAL_QCOW2="$2"

	WRAP_WORK="/var/tmp/linode-wrap-$$"
	WRAP_MNT="${WRAP_WORK}/mnt"
	WRAP_DISK="${WRAP_WORK}/bootable-disk.raw"
	WRAP_LOOP=""

	cleanup_wrap() {
		set +e
		for MP in "${WRAP_MNT}/dev/pts" "${WRAP_MNT}/dev" "${WRAP_MNT}/proc" "${WRAP_MNT}/sys" "${WRAP_MNT}/run" "${WRAP_MNT}"; do
			mountpoint -q "${MP}" && umount -lf "${MP}"
		done
		[ -n "${WRAP_LOOP}" ] && losetup -d "${WRAP_LOOP}" 2>/dev/null
		rm -rf "${WRAP_WORK}"
	}
	trap cleanup_wrap EXIT

	mkdir -p "${WRAP_MNT}"

	SRC_BYTES="$(blockdev --getsize64 "${RAW_SRC_DEV}")"
	DISK_BYTES="$(( SRC_BYTES + 16777216 ))"

	log "4a. Creating MBR-partitioned disk image (${DISK_BYTES} bytes) from partitionless Linode disk"
	truncate -s "${DISK_BYTES}" "${WRAP_DISK}"
	parted -s "${WRAP_DISK}" mklabel msdos mkpart primary ext4 1MiB 100% set 1 boot on

	WRAP_LOOP="$(losetup --find --show --partscan "${WRAP_DISK}")"
	sleep 2
	[ -b "${WRAP_LOOP}p1" ] || die "Partition ${WRAP_LOOP}p1 did not appear on loopback device"

	log "4b. Copying root filesystem into ${WRAP_LOOP}p1 and verifying ext4"
	dd if="${RAW_SRC_DEV}" of="${WRAP_LOOP}p1" bs=4M status=none
	e2fsck -fy "${WRAP_LOOP}p1" >/dev/null 2>&1 || true
	resize2fs "${WRAP_LOOP}p1" >/dev/null 2>&1 || true

	ROOT_UUID="$(blkid -s UUID -o value "${WRAP_LOOP}p1")"
	[ -n "${ROOT_UUID}" ] || die "Could not determine UUID of ${WRAP_LOOP}p1"

	log "4c. Mounting ${WRAP_LOOP}p1 (UUID=${ROOT_UUID}) and installing GRUB2 MBR bootloader"
	mount "${WRAP_LOOP}p1" "${WRAP_MNT}"

	awk -v u="${ROOT_UUID}" '$2 == "/" { $1 = "UUID=" u } { print }' "${WRAP_MNT}/etc/fstab" > "${WRAP_MNT}/etc/fstab.new"
	mv "${WRAP_MNT}/etc/fstab.new" "${WRAP_MNT}/etc/fstab"

	if [ -d "${WRAP_MNT}/etc/default/grub.d" ]; then
		find "${WRAP_MNT}/etc/default/grub.d" -type f -exec sed -i 's/^GRUB_DISABLE_LINUX_UUID=true/GRUB_DISABLE_LINUX_UUID=false/' {} + 2>/dev/null || true
	fi
	[ -f "${WRAP_MNT}/etc/default/grub" ] && sed -i 's/^GRUB_DISABLE_LINUX_UUID=true/GRUB_DISABLE_LINUX_UUID=false/' "${WRAP_MNT}/etc/default/grub"

	if [ -d "${WRAP_MNT}/etc/initramfs-tools" ]; then
		for MOD in virtio_blk virtio_scsi virtio_pci virtio_net sd_mod ext4; do
			grep -qx "${MOD}" "${WRAP_MNT}/etc/initramfs-tools/modules" 2>/dev/null || printf '%s\n' "${MOD}" >> "${WRAP_MNT}/etc/initramfs-tools/modules"
		done
	fi

	mount --bind /dev "${WRAP_MNT}/dev"
	mount --bind /dev/pts "${WRAP_MNT}/dev/pts"
	mount --bind /proc "${WRAP_MNT}/proc"
	mount --bind /sys "${WRAP_MNT}/sys"
	mount --bind /run "${WRAP_MNT}/run"

	chroot "${WRAP_MNT}" /bin/sh -c '
		command -v update-initramfs >/dev/null 2>&1 && update-initramfs -u >/dev/null 2>&1 || true
		grub-install --target=i386-pc --recheck --force "'"${WRAP_LOOP}"'" >/dev/null 2>&1
		update-grub >/dev/null 2>&1
	'

	for MP in "${WRAP_MNT}/dev/pts" "${WRAP_MNT}/dev" "${WRAP_MNT}/proc" "${WRAP_MNT}/sys" "${WRAP_MNT}/run" "${WRAP_MNT}"; do
		umount "${MP}"
	done

	log "4d. Zeroing unallocated blocks and compressing full-disk QCOW2 -> ${FINAL_QCOW2}"
	command -v zerofree >/dev/null 2>&1 && zerofree -v "${WRAP_LOOP}p1" >/dev/null 2>&1 || true
	losetup -d "${WRAP_LOOP}"
	WRAP_LOOP=""

	qemu-img convert -p -m 8 -W -f raw -O qcow2 -c "${WRAP_DISK}" "${FINAL_QCOW2}" \
		|| die "Local qemu-img convert failed on wrapped disk ${WRAP_DISK}"

	cleanup_wrap
	trap cleanup_hotswap_volume EXIT
}


driver_resolve_instance() {
        TARGET_NAME="$1"
        MATCH="$(linode_api_call GET "/v4/linode/instances"  | jq -c --arg n "${TARGET_NAME}" '[.data[] | select(.label == $n)][0]')"
        INST_ID="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.id // empty')"
        INST_IP="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.ipv4[0] // empty')"
        INST_REGION="$("${PRINTF:-printf}" '%s' "${MATCH}" | jq -r '.region // empty')"
}


vol_resolve_build_machine_id() {
        [ -n "${BUILD_MACHINE_ID:-}" ] && return 0

        ALL_INST="$(linode_api_call GET "/v4/linode/instances")"
        PUB_IP="$(curl -fsSL -m 4 "$(ipify_url)" 2>/dev/null || true)"
        CANDIDATE_IPS="$(hostname -I 2>/dev/null || true) ${PUB_IP}"

        for IP in ${CANDIDATE_IPS}; do
                BUILD_MACHINE_ID="$("${PRINTF:-printf}" '%s' "${ALL_INST}" | jq -r --arg ip "${IP}" '[.data[] | select(.ipv4[] == $ip)][0].id // empty')"
                [ -n "${BUILD_MACHINE_ID}" ] && break
        done

        if [ -z "${BUILD_MACHINE_ID}" ]; then
                MY_HOST="$(hostname -s 2>/dev/null || hostname 2>/dev/null || true)"
                [ -n "${MY_HOST}" ] && BUILD_MACHINE_ID="$("${PRINTF:-printf}" '%s' "${ALL_INST}" | jq -r --arg h "${MY_HOST}" '[.data[] | select(.label == $h)][0].id // empty')"
        fi

        [ -n "${BUILD_MACHINE_ID}" ] && [ "${BUILD_MACHINE_ID}" != "null" ] \
                || die "Build Machine is not in the same Linode API account as LINODE_TOKEN (or pass BUILD_MACHINE_ID=<ID>)"
}

linode_get_active_config_id() {
        L_TARGET="$1"
        linode_api_call GET "/v4/linode/instances/${L_TARGET}/configs" | jq -r '.data[0].id // empty'
}

vol_create_and_attach() {
        V_LABEL="$1"; V_GB="$2"; V_TARGET="$3"
        TARGET_CFG="$(linode_get_active_config_id "${V_TARGET}")"
        CFG_FIELD=""
        [ -n "${TARGET_CFG}" ] && [ "${TARGET_CFG}" != "null" ] && CFG_FIELD=",\"config_id\":${TARGET_CFG}"

        RESP="$(linode_api_call POST "/v4/volumes" \
                "{\"label\":\"${V_LABEL}\",\"size\":${V_GB},\"region\":\"${INST_REGION}\",\"linode_id\":${V_TARGET}${CFG_FIELD}}")"
        VOL_ID="$("${PRINTF:-printf}" '%s' "${RESP}" | jq -r '.id // empty')"
        VOL_DEV="/dev/disk/by-id/scsi-0Linode_Volume_${V_LABEL}"
}

vol_attach() {
        V_ID="$1"; V_TARGET="$2"
        TARGET_CFG="$(linode_get_active_config_id "${V_TARGET}")"
        CFG_FIELD=""
        [ -n "${TARGET_CFG}" ] && [ "${TARGET_CFG}" != "null" ] && CFG_FIELD=",\"config_id\":${TARGET_CFG}"

        linode_api_call POST "/v4/volumes/${V_ID}/attach" \
                "{\"linode_id\":${V_TARGET},\"persist_across_boots\":false${CFG_FIELD}}" >/dev/null
}

vol_detach() {
        V_ID="$1"
        linode_api_call POST "/v4/volumes/${V_ID}/detach" "{}" >/dev/null
}

vol_delete() {
        V_ID="$1"
        linode_api_call DELETE "/v4/volumes/${V_ID}" >/dev/null
}

vol_wait_attached() {
        V_ID="$1"; WANT_ID="$2"; TRIES=0
        while [ "${TRIES}" -lt 60 ]; do
                sleep 3; TRIES=$((TRIES + 1))
                J="$(linode_api_call GET "/v4/volumes/${V_ID}")"
                [ "$("${PRINTF:-printf}" '%s' "${J}" | jq -r '.status')" = "active" ] && [ "$("${PRINTF:-printf}" '%s' "${J}" | jq -r '.linode_id')" = "${WANT_ID}" ] && break
        done
        [ "${TRIES}" -lt 60 ] || die "Timed out waiting for Linode volume ${V_ID} to attach to ${WANT_ID}"

        if [ "${WANT_ID}" = "${INST_ID}" ]; then
                CUR_ST="$(linode_api_call GET "/v4/linode/instances/${INST_ID}" | jq -r '.status')"
                if [ "${CUR_ST}" != "running" ]; then
                        log "Booting target Linode ${INST_ID} with attached volume ${V_ID}"
                        linode_api_call POST "/v4/linode/instances/${INST_ID}/boot" "{}" >/dev/null
                        TRIES=0
                        while [ "${TRIES}" -lt 60 ]; do
                                sleep 5; TRIES=$((TRIES + 1))
                                ssh-keyscan -p "${SSH_PORT}" -T 3 "${SSH_TARGET_IP}" >/dev/null 2>&1 && break
                        done
                        [ "${TRIES}" -lt 60 ] || die "Timed out waiting for target Linode ${INST_ID} SSH on ${SSH_TARGET_IP}:${SSH_PORT}"
                fi
        fi
}

vol_wait_detached() {
        V_ID="$1"; TRIES=0
        while [ "${TRIES}" -lt 60 ]; do
                sleep 3; TRIES=$((TRIES + 1))
                J="$(linode_api_call GET "/v4/volumes/${V_ID}")"
                [ "$("${PRINTF:-printf}" '%s' "${J}" | jq -r '.status')" = "active" ] && [ "$("${PRINTF:-printf}" '%s' "${J}" | jq -r '.linode_id // "null"')" = "null" ] && return 0
        done
        die "Timed out waiting for Linode volume ${V_ID} to detach"
}

driver_export_qcow2() {
        L_ID="$1"; _L_IP="$2"; OUT_FILE="$3"
        TARGET_DISK_MB="${LINODE_SHRINK_DISK_MB:-10240}"
        [ -n "${INST_REGION:-}" ] || INST_REGION="$(linode_api_call GET "/v4/linode/instances/${L_ID}" | jq -r '.region')"

        DISK_JSON="$(linode_api_call GET "/v4/linode/instances/${L_ID}/disks" | jq -c '[.data[] | select(.filesystem != "swap")][0]')"
        DISK_ID="$("${PRINTF:-printf}" '%s' "${DISK_JSON}" | jq -r '.id // empty')"
        DISK_SIZE="$("${PRINTF:-printf}" '%s' "${DISK_JSON}" | jq -r '.size // 0')"

        log "Shutting down Linode ${L_ID} before disk resize & volume attachment"
        linode_api_call POST "/v4/linode/instances/${L_ID}/shutdown" "{}" >/dev/null 2>&1 || true
        TRIES=0
        while [ "${TRIES}" -lt 30 ]; do
                sleep 4; TRIES=$((TRIES + 1))
                [ "$(linode_api_call GET "/v4/linode/instances/${L_ID}" | jq -r '.status')" = "offline" ] && break
        done

        if [ "${DISK_SIZE}" -gt "${TARGET_DISK_MB}" ] 2>/dev/null; then
                log "Shrinking Linode root disk ${DISK_ID} (${DISK_SIZE} MB -> ${TARGET_DISK_MB} MB)"
                linode_api_call POST "/v4/linode/instances/${L_ID}/disks/${DISK_ID}/resize" "{\"size\":${TARGET_DISK_MB}}" >/dev/null
                TRIES=0
                while [ "${TRIES}" -lt 60 ]; do
                        sleep 5; TRIES=$((TRIES + 1))
                        [ "$(linode_api_call GET "/v4/linode/instances/${L_ID}/disks/${DISK_ID}" | jq -r '.status')" = "ready" ] && break
                done
                DISK_SIZE="${TARGET_DISK_MB}"
        fi

        VOL_GB="$(( (DISK_SIZE / 1024) + 2 ))"
        [ "${VOL_GB}" -lt 10 ] && VOL_GB=10
        hotswap_export_qcow2 "${L_ID}" "${OUT_FILE}" "${VOL_GB}" "/dev/sda"
        linode_api_call POST "/v4/linode/instances/${L_ID}/shutdown" "{}" >/dev/null 2>&1 || true
}
