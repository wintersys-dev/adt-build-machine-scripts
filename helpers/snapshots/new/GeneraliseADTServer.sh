#!/bin/sh
#: Name:        GeneraliseADTServer.sh
#: Purpose:     Scrubs a Wintersys ADT server (Web, DB, Reverse Proxy, Autoscaler, or Base)
#:              into a clean, credential-free, provider-agnostic golden snapshot.
#: Author:      Peter Winter
#: Date:        28/12/2026
#: Version:     1.1
#:
#: Usage:       GeneraliseADTServer.sh [--yes] [--poweroff]
set -eu
umask 022

if [ -r /home/homedir.dat ]; then
	HOME="$("${CAT:-cat}" /home/homedir.dat)"
	[ -r "${HOME}/utilities/config/Environment.sh" ] && . "${HOME}/utilities/config/Environment.sh"
else
	HOME="/root"
fi

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
	"${GREP:-grep}" '^#:' "$0" | "${CUT:-cut}" -c 4-
	exit 0
fi

USERDEL="${USERDEL:-$(command -v userdel 2>/dev/null || "${PRINTF:-printf}" '/usr/sbin/userdel')}"
BLKID="${BLKID:-$(command -v blkid 2>/dev/null || "${PRINTF:-printf}" '/usr/sbin/blkid')}"
SYNC="${SYNC:-$(command -v sync 2>/dev/null || "${PRINTF:-printf}" '/usr/bin/sync')}"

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
	"${PRINTF:-printf}" "WARNING: This will wipe ADT runtime state, credentials, SSH keys, and machine identity. Continue? [y/N]: "
	read -r CONFIRM
	case "${CONFIRM}" in y|Y|yes|YES) ;; *) "${PRINTF:-printf}" "Aborted.\n"; exit 0 ;; esac
fi

log "1. Stopping application & database services cleanly before scrub"
for SVC in nginx apache2 lighttpd php8.4-fpm php8.3-fpm php8.2-fpm php-fpm mariadb mysql postgresql postgresql@18-main postgresql@17-main cron; do
	"${SYSTEMCTL:-systemctl}" stop "${SVC}" >/dev/null 2>&1 || true
done

log "2. Scrubbing Wintersys ADT runtime state, credentials & deployment directories"
ADT_HOMEDIR=""
[ -r /home/homedir.dat ] && ADT_HOMEDIR="$("${CAT:-cat}" /home/homedir.dat 2>/dev/null || true)"
"${RM:-rm}" -f /home/homedir.dat /home/buildhome.dat

if [ -n "${ADT_HOMEDIR}" ] && [ -d "${ADT_HOMEDIR}" ]; then
	case "${ADT_HOMEDIR}" in
		/home/*)
			ADT_USER="$(basename "${ADT_HOMEDIR}")"
			"${USERDEL}" -r "${ADT_USER}" >/dev/null 2>&1 || "${RM:-rm}" -rf "${ADT_HOMEDIR}"
			;;
	esac
fi

# Wipe all credential stores, CLI configs, DB client files, and custom dotfiles in /root
"${RM:-rm}" -rf /root/.ssh /root/.aws /root/.gnupg /root/.cache
"${RM:-rm}" -rf /root/.config/exo /root/.config/doctl /root/.config/linode-cli /root/.config/gh /root/.config/glab-cli
"${RM:-rm}" -f /root/.s3cfg /root/.vultr-cli.yaml /root/.my.cnf /root/.pgpass /root/.netrc /root/.git-credentials
"${RM:-rm}" -f /root/*.dat /root/*.sh /root/*.log /root/.wget-hsts /root/.viminfo /root/.lesshst
"${FIND:-find}" /root -mindepth 1 -maxdepth 1 ! -name '.bashrc' ! -name '.profile' -exec "${RM:-rm}" -rf {} + 2>/dev/null || true


"${RM:-rm}" -f /root/.s3cfg /home/*/.s3cfg
"${RM:-rm}" -rf /root/.ssh /home/*/.ssh /var/www/html/* /etc/letsencrypt/*
"${RM:-rm}" -f /etc/nginx/sites-enabled/* /etc/apache2/sites-enabled/* /etc/lighttpd/conf-enabled/*
"${RM:-rm}" -f /var/spool/cron/crontabs/*

log "3. Configuring multi-cloud cloud-init datasources (Linode, Exoscale, DO, Vultr)"
if command -v cloud-init >/dev/null 2>&1; then
	"${MKDIR:-mkdir}" -p /etc/cloud/cloud.cfg.d
	"${CAT:-cat}" > /etc/cloud/cloud.cfg.d/99-wintersys-multicloud.cfg <<'EOF'
datasource_list: [ NoCloud, ConfigDrive, DigitalOcean, CloudStack, Vultr, Ec2, None ]
preserve_hostname: false
manage_etc_hosts: true
EOF
	"${CHMOD:-chmod}" 644 /etc/cloud/cloud.cfg.d/99-wintersys-multicloud.cfg
fi

log "4. Enforcing UUID root mount in /etc/fstab & predictable eth0 naming in GRUB"
ROOT_DEV="$("${AWK:-awk}" '$2 == "/" && $1 !~ /^#/ {print $1; exit}' /etc/fstab || true)"
if [ -n "${ROOT_DEV}" ]; then
	case "${ROOT_DEV}" in
		UUID=*) ;;
		*)
			ROOT_UUID="$("${BLKID}" -s UUID -o value "${ROOT_DEV}" 2>/dev/null || true)"
			[ -n "${ROOT_UUID}" ] && "${SED:-sed}" -i "s|^${ROOT_DEV}[[:space:]]|UUID=${ROOT_UUID} |" /etc/fstab
			;;
	esac
fi

if [ -f /etc/default/grub ] && ! "${GREP:-grep}" -q 'net.ifnames=0' /etc/default/grub; then
	"${SED:-sed}" -i 's/^GRUB_CMDLINE_LINUX="\([^"]*\)"/GRUB_CMDLINE_LINUX="\1 net.ifnames=0 biosdevname=0"/' /etc/default/grub
	"${SED:-sed}" -i 's/GRUB_CMDLINE_LINUX=" /GRUB_CMDLINE_LINUX="/' /etc/default/grub
	command -v update-grub >/dev/null 2>&1 && update-grub >/dev/null 2>&1 || true
fi

log "5. Removing provider-specific static network configs & firewall rules"
"${RM:-rm}" -f /etc/netplan/50-cloud-init.yaml /etc/netplan/*linode*.yaml /etc/netplan/*vultr*.yaml /etc/netplan/*digitalocean*.yaml
"${RM:-rm}" -f /etc/network/interfaces.d/50-cloud-init /etc/udev/rules.d/70-persistent-net.rules
"${RM:-rm}" -rf /var/lib/dhcp/* /var/lib/NetworkManager/*.lease
command -v ufw >/dev/null 2>&1 && ufw --force reset >/dev/null 2>&1 || true

log "6. Scrubbing machine-id, SSH host keys, caches & logs"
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

log "7. Resetting cloud-init state for clean first boot on target provider"
if command -v cloud-init >/dev/null 2>&1; then
	cloud-init clean --logs --seed >/dev/null 2>&1 || "${RM:-rm}" -rf /var/lib/cloud/*
fi

"${SYNC}"
log "Wintersys ADT server generalisation complete. Safe to snapshot or export."

if [ "${POWEROFF}" -eq 1 ]; then
	log "Powering off cleanly..."
	"${SYSTEMCTL:-systemctl}" poweroff
fi

