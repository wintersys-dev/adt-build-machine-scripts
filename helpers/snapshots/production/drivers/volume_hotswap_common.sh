#!/bin/sh
#: Name:        volume_hotswap_common.sh
#: Purpose:     Shared Block Storage hot-swap engine for Linode, DigitalOcean & Vultr.
#: Author:      Peter Winter
#: Date:        29/12/2026
#: Version:     1.2

hotswap_export_qcow2() {
	TARGET_ID="$1"; OUT_FILE="$2"; VOL_SIZE_GB="$3"; ROOT_BLOCK_DEV="$4"
	vol_resolve_build_machine_id

	VOL_LABEL="ws-snap-$$"; VOL_ID=""; VOL_DEV=""
	cleanup_hotswap_volume() {
		if [ -n "${VOL_ID:-}" ]; then
			vol_detach "${VOL_ID}" "${BUILD_MACHINE_ID:-}" >/dev/null 2>&1 || true
			vol_detach "${VOL_ID}" "${TARGET_ID}" >/dev/null 2>&1 || true
			vol_wait_detached "${VOL_ID}" >/dev/null 2>&1 || true
			vol_delete "${VOL_ID}" >/dev/null 2>&1 || true
		fi
	}
	trap cleanup_hotswap_volume EXIT

	log "1. Creating ${VOL_SIZE_GB} GB volume '${VOL_LABEL}' and attaching to target (${TARGET_ID})"
	vol_create_and_attach "${VOL_LABEL}" "${VOL_SIZE_GB}" "${TARGET_ID}"
	vol_wait_attached "${VOL_ID}" "${TARGET_ID}"

	log "2. Generalising, remounting ${SSH_TARGET_IP} read-only & cloning ${ROOT_BLOCK_DEV} -> ${VOL_DEV}"
	GEN_PREFIX=""
	[ "${SKIP_GENERALISE:-0}" -eq 0 ] && GEN_PREFIX='TARGET_HOME=$(cat /home/homedir.dat) && "${TARGET_HOME}/utilities/snapshots/GeneraliseADTServer.sh" --yes && '

	adt_ssh_exec "${SSH_TARGET_IP}" \
		"DEBIAN_FRONTEND=noninteractive ${PRINTF:-printf} '%s\n' '${SERVER_USER_PASSWORD}' | sudo -S sh -c 'cd / && ${GEN_PREFIX}for H in /sys/class/scsi_host/host*/scan; do [ -w \"\$H\" ] && echo \"- - -\" > \"\$H\"; done; command -v udevadm >/dev/null 2>&1 && udevadm settle --timeout=10 || sleep 3; [ -b ${VOL_DEV} ] || exit 1; sync && echo 1 > /proc/sys/kernel/sysrq && echo u > /proc/sysrq-trigger && sleep 2 && dd if=${ROOT_BLOCK_DEV} of=${VOL_DEV} bs=4M status=none && sync'" \
		|| die "Failed to generalise and clone ${ROOT_BLOCK_DEV} onto ${VOL_DEV}"

	log "3. Hot-swapping volume ${VOL_ID} -> Build Machine (${BUILD_MACHINE_ID})"
	vol_detach "${VOL_ID}" "${TARGET_ID}"
	vol_wait_detached "${VOL_ID}"
	vol_attach "${VOL_ID}" "${BUILD_MACHINE_ID}"
	vol_wait_attached "${VOL_ID}" "${BUILD_MACHINE_ID}"
	for H in /sys/class/scsi_host/host*/scan; do [ -w "$H" ] && echo "- - -" > "$H"; done
	command -v udevadm >/dev/null 2>&1 && udevadm settle --timeout=10 || sleep 3
	[ -b "${VOL_DEV}" ] || die "Volume device did not appear on Build Machine: ${VOL_DEV}"

	log "4. Zeroing unallocated blocks & compressing QCOW2 -> ${OUT_FILE}"
	command -v zerofree >/dev/null 2>&1 && zerofree "${VOL_DEV}" >/dev/null 2>&1 || true
	qemu-img convert -p -m 8 -W -f raw -O qcow2 -c "${VOL_DEV}" "${OUT_FILE}" || die "qemu-img convert failed"

	cleanup_hotswap_volume
	VOL_ID=""
	trap - EXIT
}
