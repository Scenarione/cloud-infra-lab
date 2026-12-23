#!/bin/sh
set -eu

CERT_DIR="/etc/nginx/certs"
CERT_FILE="${CERT_DIR}/server.crt"
KEY_FILE="${CERT_DIR}/server.key"

mkdir -p "${CERT_DIR}"

if [ ! -f "${CERT_FILE}" ] || [ ! -f "${KEY_FILE}" ]; then
    if ! command -v openssl >/dev/null 2>&1; then
        apk add --no-cache openssl >/dev/null
    fi
    echo "[nginx-init] Generating self-signed TLS certificate for local/IP bootstrap..."
    openssl req -x509 -nodes -newkey rsa:2048 \
        -days 365 \
        -keyout "${KEY_FILE}" \
        -out "${CERT_FILE}" \
        -subj "/CN=cloud-infra-lab.local/O=CloudInfraLab" >/dev/null 2>&1
    chmod 600 "${KEY_FILE}"
fi
