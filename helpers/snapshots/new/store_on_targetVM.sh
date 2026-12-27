
#Store this under utilities/processing/GeneraliseSnapshot.sh


#!/bin/sh
#: Name:        GeneraliseSnapshot.sh
#: Purpose:     Generalises a built Debian/Ubuntu VM into a provider-agnostic golden snapshot
#:              compatible with Linode, Exoscale, DigitalOcean, and Vultr.
#: Author:      Peter Winter
#: Date:        27/12/2026
#: Version:     1.0
#:
#: Usage:       GeneraliseSnapshot.sh [--yes] [--poweroff]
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

FORCE=0
POWEROFF=0

while [ "$#" -gt 0 ]; do
	case "$1" in
		-y|--yes)   FORCE=1; shift ;;
		--poweroff) POWEROFF=1; shift ;;
		*)          "${PRINTF:-printf}" "ERROR: Unknown argument: %s\n" "$1" >&2; exit 1 ;;
	esac
done

die() { "${PRINTF:-printf}" "ERROR: %s\n" "$*" >&2; exit 1; }
log() { "${PRINTF:-printf}" "\n==> %s\n" "$*"; }

[ "$("${ID:-id}" -u)" -eq 0 ] || die "Run as root."

if [ "${FORCE}" -eq 0 ]; then
	"${PRINTF:-printf}" "This will strip SSH host keys, machine-id, cloud-init state, and provider network configs. Continue? [y/N]: "
	read -r CONFIRM
	case "${CONFIRM}" in y|Y|yes|YES) ;; *) "${PRINTF:-printf}" "Aborted.\n"; exit 0 ;; esac
fi

log "1. Configuring multi-cloud cloud-init datasources"
if command -v cloud-init >/dev/null 2>&1; then
	"${MKDIR:-mkdir}" -p /etc/cloud/cloud.cfg.d
	"${CAT:-cat}" > /etc/cloud/cloud.cfg.d/99-wintersys-multicloud.cfg <<'EOF'
datasource_list: [ NoCloud, ConfigDrive, DigitalOcean, CloudStack, Vultr, Ec2, None ]
preserve_hostname: false
manage_etc_hosts: true
EOF
	"${CHMOD:-chmod}" 644 /etc/cloud/cloud.cfg.d/99-wintersys-multicloud.cfg
fi

log "2. Enforcing UUID root mount in /etc/fstab and predictable eth0 naming in GRUB"
ROOT_DEV="$("${AWK:-awk}" '$2 == "/" && $1 !~ /^#/ {print $1; exit}' /etc/fstab || true)"
if [ -n "${ROOT_DEV}" ]; then
	case "${ROOT_DEV}" in
		UUID=*) ;;
		*)
			ROOT_UUID="$(blkid -s UUID -o value "${ROOT_DEV}" 2>/dev/null || true)"
			if [ -n "${ROOT_UUID}" ]; then
				"${SED:-sed}" -i "s|^${ROOT_DEV}[[:space:]]|UUID=${ROOT_UUID} |" /etc/fstab
			fi
			;;
	esac
fi

if [ -f /etc/default/grub ]; then
	if ! "${GREP:-grep}" -q 'net.ifnames=0' /etc/default/grub; then
		"${SED:-sed}" -i 's/^GRUB_CMDLINE_LINUX="\([^"]*\)"/GRUB_CMDLINE_LINUX="\1 net.ifnames=0 biosdevname=0"/' /etc/default/grub
		"${SED:-sed}" -i 's/GRUB_CMDLINE_LINUX=" /GRUB_CMDLINE_LINUX="/' /etc/default/grub
		command -v update-grub >/dev/null 2>&1 && update-grub >/dev/null 2>&1 || true
	fi
fi

log "3. Removing provider-specific static network configs and udev rules"
"${RM:-rm}" -f /etc/netplan/50-cloud-init.yaml /etc/netplan/*linode*.yaml /etc/netplan/*vultr*.yaml /etc/netplan/*digitalocean*.yaml
"${RM:-rm}" -f /etc/network/interfaces.d/50-cloud-init /etc/udev/rules.d/70-persistent-net.rules
"${RM:-rm}" -rf /var/lib/dhcp/* /var/lib/NetworkManager/*.lease

log "4. Scrubbing machine-id, SSH host keys, and ephemeral runtime state"
: > /etc/machine-id
if [ -f /var/lib/dbus/machine-id ]; then
	"${RM:-rm}" -f /var/lib/dbus/machine-id
	"${LN:-ln}" -sf /etc/machine-id /var/lib/dbus/machine-id
fi

"${RM:-rm}" -f /etc/ssh/ssh_host_*
"${RM:-rm}" -rf /tmp/* /var/tmp/* /var/cache/apt/archives/*.deb /var/lib/apt/lists/*
"${FIND:-find}" /var/log -type f -exec truncate -s 0 {} + 2>/dev/null || true

for HIST in /root/.bash_history /root/.sh_history /home/*/.bash_history /home/*/.sh_history; do
	[ -f "${HIST}" ] && : > "${HIST}"
done
unset HISTFILE

log "5. Cleaning cloud-init state so next boot runs fresh"
if command -v cloud-init >/dev/null 2>&1; then
	cloud-init clean --logs --seed >/dev/null 2>&1 || "${RM:-rm}" -rf /var/lib/cloud/*
fi

sync
log "VM generalisation complete. Ready for snapshot capture or disk export."

if [ "${POWEROFF}" -eq 1 ]; then
	log "Powering off cleanly..."
	systemctl poweroff
fi
