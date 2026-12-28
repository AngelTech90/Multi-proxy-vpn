#!/usr/bin/env bash
# setup-ssh-pc.sh
# Run ON THIS PC (with sudo) to configure OpenSSH (port 2222, key-auth only),
# tmux, ufw, and verify/install Tailscale.

set -euo pipefail

USERNAME="${1:-$(whoami)}"
SSH_PORT="${2:-2222}"

echo "[PC] Installing openssh-server, tmux, curl..."
sudo apt-get update -y
sudo apt-get install -y openssh-server tmux curl ca-certificates gnupg

echo "[PC] Ensuring user '$USERNAME' exists"
if ! id "$USERNAME" >/dev/null 2>&1; then
  sudo useradd -m -s /bin/bash "$USERNAME"
fi

echo "[PC] Writing sshd config (/etc/ssh/sshd_config.d/99-termux.conf)"
sudo tee /etc/ssh/sshd_config.d/99-termux.conf >/dev/null <<EOF
Port $SSH_PORT
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
AuthorizedKeysFile .ssh/authorized_keys
X11Forwarding no
AllowUsers $USERNAME
ClientAliveInterval 30
ClientAliveCountMax 3
EOF

echo "[PC] Enabling and reloading sshd"
if systemctl list-unit-files | grep -q ssh.service; then
  sudo systemctl enable --now ssh
  sudo systemctl reload ssh
elif systemctl list-unit-files | grep -q sshd.service; then
  sudo systemctl enable --now sshd
  sudo systemctl reload sshd
else
  sudo service ssh restart 2>/dev/null || sudo service sshd restart 2>/dev/null || true
fi

echo "[PC] Configuring firewall (ufw)"
if command -v ufw >/dev/null 2>&1; then
  sudo ufw allow "$SSH_PORT/tcp" comment "Termux SSH over Tailscale"
  sudo ufw --force enable
fi

echo "[PC] Checking Tailscale"
if ! command -v tailscale >/dev/null 2>&1; then
  echo "[PC] Installing Tailscale..."
  curl -fsSL https://tailscale.com/install.sh | sh
fi

if tailscale status >/dev/null 2>&1; then
  echo "[PC] Tailscale IP: $(tailscale ip -4)"
else
  echo "[PC] Tailscale is not logged in. Run: sudo tailscale up"
fi

echo
echo "[PC] DONE."
echo "Next: add your Termux public key (~/.ssh/id_ed25519.pub) to /home/$USERNAME/.ssh/authorized_keys"
