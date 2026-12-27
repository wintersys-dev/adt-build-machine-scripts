#!/bin/sh
# Pure POSIX sh + OpenSSL S3 Signature V4 PUT/GET/DELETE helper (no aws-cli or s3cmd needed)

s3_sigv4_request() {
	METHOD="$1"       # PUT, GET, DELETE
	HOST="$2"         # e.g. sos-ch-gva-2.exo.io
	URI_PATH="$3"     # e.g. /wintersys-snapshots/image.qcow2
	REGION="$4"       # e.g. ch-gva-2
	ACCESS_KEY="$5"
	SECRET_KEY="$6"
	LOCAL_FILE="${7:-}"
	ACL_HDR="${8:-}"  # e.g. public-read

	DATE_LONG="$(date -u +%Y%m%dT%H%M%SZ)"
	DATE_SHORT="$(printf '%s' "${DATE_LONG}" | cut -c 1-8)"

	if [ "${METHOD}" = "PUT" ] && [ -n "${LOCAL_FILE}" ]; then
		PAYLOAD_HASH="$(openssl dgst -sha256 -r "${LOCAL_FILE}" | awk '{print $1}')"
	else
		PAYLOAD_HASH="$(printf '' | openssl dgst -sha256 -r | awk '{print $1}')"
	fi

	CANON_HDRS="host:${HOST}\nx-amz-content-sha256:${PAYLOAD_HASH}\nx-amz-date:${DATE_LONG}\n"
	SIGNED_HDRS="host;x-amz-content-sha256;x-amz-date"
	if [ -n "${ACL_HDR}" ]; then
		CANON_HDRS="host:${HOST}\nx-amz-acl:${ACL_HDR}\nx-amz-content-sha256:${PAYLOAD_HASH}\nx-amz-date:${DATE_LONG}\n"
		SIGNED_HDRS="host;x-amz-acl;x-amz-content-sha256;x-amz-date"
	fi

	CANON_REQ="${METHOD}\n${URI_PATH}\n\n${CANON_HDRS}\n${SIGNED_HDRS}\n${PAYLOAD_HASH}"
	CANON_HASH="$(printf '%b' "${CANON_REQ}" | openssl dgst -sha256 -r | awk '{print $1}')"

	CRED_SCOPE="${DATE_SHORT}/${REGION}/s3/aws4_request"
	STR_TO_SIGN="AWS4-HMAC-SHA256\n${DATE_LONG}\n${CRED_SCOPE}\n${CANON_HASH}"

	K_DATE="$(printf '%s' "${DATE_SHORT}" | openssl dgst -sha256 -mac HMAC -macopt "key:AWS4${SECRET_KEY}" -binary)"
	K_REGION="$(printf '%s' "${REGION}"   | openssl dgst -sha256 -mac HMAC -macopt "hexkey:$(printf '%s' "${K_DATE}" | od -An -tx1 | tr -d ' \n')" -binary)"
	K_SERVICE="$(printf 's3'               | openssl dgst -sha256 -mac HMAC -macopt "hexkey:$(printf '%s' "${K_REGION}" | od -An -tx1 | tr -d ' \n')" -binary)"
	K_SIGNING="$(printf 'aws4_request'     | openssl dgst -sha256 -mac HMAC -macopt "hexkey:$(printf '%s' "${K_SERVICE}" | od -An -tx1 | tr -d ' \n')" -binary)"
	SIGNATURE="$(printf '%b' "${STR_TO_SIGN}" | openssl dgst -sha256 -mac HMAC -macopt "hexkey:$(printf '%s' "${K_SIGNING}" | od -An -tx1 | tr -d ' \n')" -r | awk '{print $1}')"

	AUTH="AWS4-HMAC-SHA256 Credential=${ACCESS_KEY}/${CRED_SCOPE}, SignedHeaders=${SIGNED_HDRS}, Signature=${SIGNATURE}"
	URL="https://${HOST}${URI_PATH}"

	if [ "${METHOD}" = "PUT" ]; then
		if [ -n "${ACL_HDR}" ]; then
			curl -fsSL -X PUT -T "${LOCAL_FILE}" \
				-H "Host: ${HOST}" -H "x-amz-acl: ${ACL_HDR}" \
				-H "x-amz-content-sha256: ${PAYLOAD_HASH}" -H "x-amz-date: ${DATE_LONG}" \
				-H "Authorization: ${AUTH}" "${URL}" >/dev/null
		else
			curl -fsSL -X PUT -T "${LOCAL_FILE}" \
				-H "Host: ${HOST}" \
				-H "x-amz-content-sha256: ${PAYLOAD_HASH}" -H "x-amz-date: ${DATE_LONG}" \
				-H "Authorization: ${AUTH}" "${URL}" >/dev/null
		fi
	elif [ "${METHOD}" = "GET" ]; then
		curl -fsSL -o "${LOCAL_FILE}" \
			-H "Host: ${HOST}" \
			-H "x-amz-content-sha256: ${PAYLOAD_HASH}" -H "x-amz-date: ${DATE_LONG}" \
			-H "Authorization: ${AUTH}" "${URL}"
	elif [ "${METHOD}" = "DELETE" ]; then
		curl -fsSL -X DELETE \
			-H "Host: ${HOST}" \
			-H "x-amz-content-sha256: ${PAYLOAD_HASH}" -H "x-amz-date: ${DATE_LONG}" \
			-H "Authorization: ${AUTH}" "${URL}" >/dev/null 2>&1 || true
	fi
}
