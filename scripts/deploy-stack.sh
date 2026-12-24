#!/usr/bin/env bash
set -euo pipefail

# Deploy the Docker Compose stack to the provisioned AWS EC2 edge host over SSH.
# Usage: ./scripts/deploy-stack.sh <EDGE_PUBLIC_IP> [ADMIN_USER]

EDGE_IP="${1:?Usage: $0 <EDGE_PUBLIC_IP> [ADMIN_USER]}"
ADMIN_USER="${2:-ubuntu}"
REMOTE_DIR="/opt/cloud-infra-lab"

echo "[deploy] Waiting for cloud-init to finish on ${EDGE_IP}..."
ssh -o StrictHostKeyChecking=accept-new "${ADMIN_USER}@${EDGE_IP}" "cloud-init status --wait"

echo "[deploy] Uploading stack/ directory to ${ADMIN_USER}@${EDGE_IP}:${REMOTE_DIR}/..."
scp -r stack "${ADMIN_USER}@${EDGE_IP}:${REMOTE_DIR}/"

echo "[deploy] Starting hardened container stack..."
ssh "${ADMIN_USER}@${EDGE_IP}" bash -s <<'REMOTE_EOF'
set -euo pipefail
cd /opt/cloud-infra-lab/stack
if [ ! -f .env ]; then
  PG_PASS="$(openssl rand -hex 20)"
  GF_PASS="$(openssl rand -hex 16)"
  cat >.env <<EOF
APP_ENV=production
POSTGRES_DB=infralab
POSTGRES_USER=appuser
POSTGRES_PASSWORD=${PG_PASS}
GRAFANA_ADMIN_USER=admin
GRAFANA_ADMIN_PASSWORD=${GF_PASS}
EOF
  chmod 600 .env
  echo "[deploy] Generated strong random credentials in /opt/cloud-infra-lab/stack/.env"
fi
chmod +x nginx/entrypoint.sh
docker compose up -d --build
docker compose ps
REMOTE_EOF

echo "[deploy] Done. Verify HTTPS health: curl -sk https://${EDGE_IP}/healthz"
