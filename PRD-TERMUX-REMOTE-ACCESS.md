# PRD — Termux Remote Access to PC (SSH + Tailscale + tmux + optional Web UI)

**Goal:** From a Termux terminal on an Android phone, SSH into this Linux PC over an existing Tailscale mesh, keep long-running jobs alive with tmux, and optionally control the PC terminal from a phone browser via a local web app.

**Target devices:**
- **PC:** this machine (Linux, Tailscale already installed)
- **Phone:** Android + Termux (Tailscale app or `pkg install tailscale`)

---

## 1. Requirements

### PC (this machine)
| Requirement | Detail |
|-------------|--------|
| OS | Linux (Debian/Ubuntu-based assumed; `apt` used) |
| Tailscale | Already installed; node must be logged in (`tailscale status` works) |
| User | Non-root sudo user (e.g. `goldentiger`) |
| SSH | `openssh-server` installed, configured on port `2222`, key-auth only |
| Persistence | `tmux` installed so jobs survive SSH disconnect |
| Firewall | `ufw` allows `2222/tcp` (optional if Tailscale handles it) |

### Termux (Android phone)
| Requirement | Detail |
|-------------|--------|
| App | Termux from F-Droid or Google Play |
| Packages | `openssh`, `tailscale` (via `pkg`) |
| Tailscale | Same Tailscale account as PC; `tailscale ip -4` returns `100.x.x.x` |
| SSH key | `ed25519` key generated in Termux; public key copied to PC `~/.ssh/authorized_keys` |

---

## 2. Architecture

```
Phone (Termux + Tailscale app) ── WireGuard ── PC (sshd + tmux + Tailscale)
   100.x.x.y                              100.x.x.z
      │                                          │
      └── ssh -p 2222 user@100.x.x.z  ────────► tmux session
```

No port forwarding, no public IP, no exposing port 22 to the internet.

---

## 3. Phase 1 — PC Environment Setup (run ON this PC)

Save as `setup-ssh-pc.sh`, make executable, run once.

```bash
#!/usr/bin/env bash
# setup-ssh-pc.sh
# Run ON THE PC. Installs openssh-server + tmux, hardens sshd, opens firewall.

set -euo pipefail

USERNAME="${1:-$(whoami)}"
SSH_PORT="${2:-2222}"

echo "[PC] Updating packages"
sudo apt-get update -y
sudo apt-get install -y openssh-server tmux curl ca-certificates gnupg

echo "[PC] Ensuring user '$USERNAME'"
if ! id "$USERNAME" >/dev/null 2>&1; then
  sudo useradd -m -s /bin/bash "$USERNAME"
fi

echo "[PC] Writing sshd config (port $SSH_PORT, key-auth only)"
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

echo "[PC] Enabling/reloading sshd"
if systemctl list-unit-files | grep -q ssh.service; then
  sudo systemctl enable --now ssh
  sudo systemctl reload ssh
elif systemctl list-unit-files | grep -q sshd.service; then
  sudo systemctl enable --now sshd
  sudo systemctl reload sshd
else
  sudo service ssh restart 2>/dev/null || sudo service sshd restart 2>/dev/null || true
fi

echo "[PC] Firewall"
if command -v ufw >/dev/null 2>&1; then
  sudo ufw allow "$SSH_PORT/tcp" comment "Termux SSH over Tailscale"
  sudo ufw --force enable
fi

echo "[PC] Tailscale IP:"
tailscale ip -4 || echo "[PC] Tailscale not logged in. Run: tailscale up"

echo
echo "[PC] DONE. Note the Tailscale IP above."
echo "[PC] Next: add Termux public key to /home/$USERNAME/.ssh/authorized_keys"
echo "[PC]   Example: cat id_ed25519.pub >> /home/$USERNAME/.ssh/authorized_keys"
```

**PC verification:**
```bash
tailscale ip -4                 # note IP, e.g. 100.64.0.5
ssh -p 2222 localhost           # should refuse password / require key
systemctl status ssh            # active
tmux -V                         # tmux installed
```

---

## 4. Phase 2 — Termux Environment Setup (run IN Termux)

Save as `connect-pc.sh`, make executable, run whenever you want to connect.

```bash
#!/usr/bin/env bash
# connect-pc.sh
# Run IN TERMUX. Connects to PC over Tailscale + SSH, attaches tmux.

set -euo pipefail

PC_USER="${PC_USER:-goldentiger}"
PC_IP="${PC_IP:-}"              # <-- set to PC's Tailscale IP (tailscale ip -4 on PC)
SSH_PORT="${SSH_PORT:-2222}"
SESSION="${SESSION:-research}"
KEY="$HOME/.ssh/id_ed25519"

echo "[TERMUX] Installing packages"
pkg update -y
pkg install -y openssh tailscale

echo "[TERMUX] Generating SSH key (if missing)"
if [ ! -f "$KEY" ]; then
  ssh-keygen -t ed25519 -f "$KEY" -N ""
  echo "[TERMUX] Created $KEY.pub  -> copy this to the PC's ~/.ssh/authorized_keys"
fi

echo "[TERMUX] Tailscale status"
tailscale status >/dev/null 2>&1 || {
  echo "[TERMUX] Not logged into Tailscale. Run: tailscale up"
  echo "[TERMUX] Authenticate in the browser, then re-run this script."
  exit 1
}

if [ -z "$PC_IP" ]; then
  echo "[TERMUX] ERROR: Set PC_IP to your PC's Tailscale IP and re-run"
  echo "[TERMUX]   Example: PC_IP=100.64.0.5 ./connect-pc.sh"
  exit 1
fi

echo "[TERMUX] Connecting to $PC_USER@$PC_IP:$SSH_PORT ..."
ssh -i "$KEY" -p "$SSH_PORT" \
    -o ServerAliveInterval=30 \
    -o ServerAliveCountMax=3 \
    -o StrictHostKeyChecking=accept-new \
    "$PC_USER@$PC_IP" \
    "tmux attach -t $SESSION || tmux new -s $SESSION"
```

**Termux first-time steps:**
```bash
# 1. Install packages
pkg update && pkg install -y openssh tailscale

# 2. Generate key
ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519 -N ""

# 3. Copy public key to PC (replace IP)
cat ~/.ssh/id_ed25519.pub | ssh -p 2222 goldentiger@100.64.0.5 \
    "mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"

# 4. Connect
PC_IP=100.64.0.5 ./connect-pc.sh
```

---

## 5. Phase 3 — Keep Jobs Running (tmux)

Inside the PC (over SSH from Termux):

| Action | Key / Command |
|--------|---------------|
| Create named session | `tmux new -s research` |
| Detach (job keeps running) | `Ctrl+b`, then `d` |
| Reattach later | `tmux attach -t research` |
| List sessions | `tmux ls` |
| Kill session | `tmux kill-session -t research` |

**Workflow:**
1. `tmux new -s research`
2. Start your long job (e.g. `python3 research-agent.py`, `docker compose up`, etc.)
3. `Ctrl+b d` → detach; close Termux/SSH; job continues on PC
4. Later, reconnect with `./connect-pc.sh` → auto-attaches to `research`

---

## 6. Phase 4 — Local Web App (phone browser → PC terminal)

Optional: control the PC terminal from your phone's browser over Tailscale without an SSH client.

| Project | Runs on | What it gives you | Best for |
|---------|---------|-------------------|----------|
| **termote** (termote.ohnice.app) | PC | Password-protected PWA serving tmux/Zellij sessions over LAN/Tailscale | **Recommended** — phone browser sees PC tmux |
| **terwo** (elkom14a/terwo) | Termux | Web file manager + terminal + system info | Managing Termux itself from phone |
| **mux-web-ui** (mcpe500/mux-web-ui) | Termux or PC | Single binary: PTY terminal, file manager, editor | Local web desktop inside Termux |

**termote quick start (on PC):**
```bash
# On PC
curl -fsSL https://termote.ohnice.app/install.sh | sh   # or per project docs
termote --session tmux --host 0.0.0.0 --port 8080
# Then on phone browser: http://<PC-TAILSCALE-IP>:8080
```

---

## 7. YOLO Mode — gentle-shell / pi Agent Permissions

If you run a `pi` agent inside Termux to execute this PRD automatically and you do **not** want it to stop and ask for permission on every file write or command:

### pi CLI flag (confirmed)
```bash
pi --no-approve ...
```
From `pi --help`: `--no-approve, -na` — Ignore project-local files for this run. This skips project-local approval gates.

### gentle-shell YOLO guidance
- Check your gentle-shell settings / config for an auto-approve or YOLO toggle.
- If a `gentle-ai review` or native review gate is enabled, the agent will still pause at review boundaries; that is by design and cannot be bypassed via CLI flags alone.
- For unattended execution in Termux, prefer running scripts directly (`bash setup-ssh-pc.sh`) rather than through a permission-gated agent, or run the agent with `--no-approve` and accept that it will mutate files without asking.

**Recommended invocation for unattended agent runs:**
```bash
pi --no-approve --no-session --model gemini-4-hydrogen --print -- "Execute PRD-TERMUX-REMOTE-ACCESS.md on this PC"
```

---

## 8. Acceptance Criteria (Definition of Done)

- [ ] PC `tailscale ip -4` returns a `100.x.x.x` address
- [ ] PC `ssh -p 2222 localhost` requires key, no password
- [ ] Termux can `ssh goldentiger@<PC-TAILSCALE-IP> -p 2222`
- [ ] `tmux attach -t research` resumes a detached session after SSH disconnect
- [ ] A command started in tmux keeps running after the Termux SSH session is closed
- [ ] (Optional) Phone browser opens the local web app at `<PC-TAILSCALE-IP>:<PORT>`

---

## 9. Troubleshooting

| Symptom | Fix |
|---------|-----|
| `ssh: connect to host ... port 2222: Connection refused` | Check `sshd` is running (`systemctl status ssh`) and Tailscale is up on both sides |
| `Permission denied (publickey)` | Append Termux `id_ed25519.pub` to PC `~/.ssh/authorized_keys`; check `chmod 700 ~/.ssh` and `chmod 600 ~/.ssh/authorized_keys` |
| Job dies when SSH closes | You forgot `tmux`; start the job inside `tmux new -s research` |
| Android kills Tailscale in background | Keep Termux open in foreground, or use Termux:Boot / Termux:Widgets to keep services alive |

---

**Notes:** Tailscale was confirmed already installed on this PC; this PRD reuses it and does not re-install Tailscale unless `tailscale status` fails.
