#!/bin/sh
#: Name:        prompt_credentials.sh
#: Purpose:     Interactive /dev/tty credential & datastore prompt helper for ResolveSnapshotImage.sh & TransferSnapshot.sh
#: Author:      Peter Winter
#: Date:        27/12/2026
#: Version:     1.1

prompt_value() {
	VAR_NAME="$1"
	PROMPT_TEXT="$2"
	DEFAULT_VAL="${3:-}"

	eval "CUR_VAL=\${${VAR_NAME}:-}"
	[ -n "${CUR_VAL}" ] && return 0

	if [ ! -t 0 ] && [ ! -r /dev/tty ]; then
		if [ -n "${DEFAULT_VAL}" ]; then
			export "${VAR_NAME}=${DEFAULT_VAL}"
			return 0
		fi
		die "Required setting ${VAR_NAME} is not set (and no interactive TTY available)"
	fi

	if [ -n "${DEFAULT_VAL}" ]; then
		printf "%s [%s]: " "${PROMPT_TEXT}" "${DEFAULT_VAL}" >/dev/tty
	else
		printf "%s: " "${PROMPT_TEXT}" >/dev/tty
	fi
	read -r INPUT_VAL </dev/tty
	[ -z "${INPUT_VAL}" ] && INPUT_VAL="${DEFAULT_VAL}"

	[ -n "${INPUT_VAL}" ] || die "Empty value provided for ${VAR_NAME}"
	export "${VAR_NAME}=${INPUT_VAL}"
}

prompt_secret() {
	VAR_NAME="$1"
	PROMPT_TEXT="$2"

	eval "CUR_VAL=\${${VAR_NAME}:-}"
	[ -n "${CUR_VAL}" ] && return 0

	if [ ! -t 0 ] && [ ! -r /dev/tty ]; then
		die "Required credential ${VAR_NAME} is not set (and no interactive TTY available)"
	fi

	printf "%s: " "${PROMPT_TEXT}" >/dev/tty
	stty -echo </dev/tty 2>/dev/null || true
	read -r INPUT_VAL </dev/tty
	stty echo </dev/tty 2>/dev/null || true
	printf "\n" >/dev/tty

	[ -n "${INPUT_VAL}" ] || die "Empty value provided for ${VAR_NAME}"
	export "${VAR_NAME}=${INPUT_VAL}"
}

ensure_provider_credentials() {
	PROV="$1"
	NEED_STORAGE="${2:-0}"

	case "${PROV}" in
		linode)
			prompt_secret "LINODE_TOKEN" "Enter Linode API v4 Token (LINODE_TOKEN)"
			;;
		exoscale)
			prompt_secret "EXOSCALE_API_KEY" "Enter Exoscale API Key (EXOSCALE_API_KEY)"
			prompt_secret "EXOSCALE_API_SECRET" "Enter Exoscale API Secret (EXOSCALE_API_SECRET)"
			;;
		digitalocean)
			prompt_secret "DIGITALOCEAN_ACCESS_TOKEN" "Enter DigitalOcean API Token (DIGITALOCEAN_ACCESS_TOKEN)"
			if [ "${NEED_STORAGE}" -eq 1 ]; then
				prompt_value  "SPACES_REGION" "Enter DigitalOcean Spaces Region" "lon1"
				prompt_secret "SPACES_ACCESS_KEY" "Enter DigitalOcean Spaces Access Key (SPACES_ACCESS_KEY)"
				prompt_secret "SPACES_SECRET_KEY" "Enter DigitalOcean Spaces Secret Key (SPACES_SECRET_KEY)"
			fi
			;;
		vultr)
			prompt_secret "VULTR_API_KEY" "Enter Vultr API v2 Key (VULTR_API_KEY)"
			if [ "${NEED_STORAGE}" -eq 1 ]; then
				prompt_value  "VULTR_OBJ_CLUSTER" "Enter Vultr Object Storage Cluster Host" "https://vultrobjects.com"
				prompt_secret "VULTR_OBJ_ACCESS_KEY" "Enter Vultr Object Storage Access Key (VULTR_OBJ_ACCESS_KEY)"
				prompt_secret "VULTR_OBJ_SECRET_KEY" "Enter Vultr Object Storage Secret Key (VULTR_OBJ_SECRET_KEY)"
			fi
			;;
	esac
}

ensure_datastore_credentials() {
	prompt_value  "DATASTORE_BUCKET" "Enter S3 Datastore Bucket Name (DATASTORE_BUCKET)"
	prompt_value  "DATASTORE_ENDPOINT" "Enter S3 Datastore Hostname (e.g. sos-ch-gva-2.exo.io or https://amazonaws.com)"
	prompt_value  "DATASTORE_REGION" "Enter S3 Datastore Region" "us-east-1"
	prompt_secret "DATASTORE_ACCESS_KEY" "Enter S3 Datastore Access Key (DATASTORE_ACCESS_KEY)"
	prompt_secret "DATASTORE_SECRET_KEY" "Enter S3 Datastore Secret Key (DATASTORE_SECRET_KEY)"
}
