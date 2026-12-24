#!/usr/bin/env bash
set -euo pipefail

# Standalone idempotent host-hardening script (also baked into terraform/cloud-init/edge-init.yaml.tftpl).
# Usage: sudo ./scripts/harden.sh <ADMIN_SSH_CIDR> <ADMIN_USER>

ADMIN_SSH_CIDR="${1:?Usage: sudo $0 <ADMIN_SSH_CIDR> <ADMIN_USER>}"
ADMIN_USER="${2:-ubuntu}"

if [[ "${ADMIN_SSH_CIDR}" == "0.0.0.0/0" || "${ADMIN_SSH_CIDR}" == "*" ]]; then
  echo "ERROR: Refusing wildcard SSH CIDR (${ADMIN_SSH_CIDR}). Pass a /32 IP." >&2
  exit 1
fi

echo "[harden] Locking SSH daemon configuration..."
cat >/etc/ssh/sshd_config.d/99-hardening.conf <<EOF
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
ChallengeResponseAuthentication no
PubkeyAuthentication yes
MaxAuthTries 3
LoginGraceTime 30
AllowUsers ${ADMIN_USER}
EOF

echo "[harden] Configuring Fail2ban sshd jail..."
cat >/etc/fail2ban/jail.d/sshd.local <<'EOF'
[sshd]
enabled = true
port = ssh
maxretry = 4
bantime = 3600
findtime = 600
EOF

echo "[harden] Applying UFW default-deny firewall rules..."
ufw --force reset
ufw default deny incoming
ufw default allow outgoing
ufw allow from "${ADMIN_SSH_CIDR}" to any port 22 proto tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw --force enable

systemctl reload ssh || systemctl restart sshd
systemctl enable --now fail2ban

echo "[harden] Complete. Active UFW rules:"
ufw status verbose
