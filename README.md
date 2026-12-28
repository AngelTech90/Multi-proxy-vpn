# Multi-Proxy VPN System

Portable VPN system with automatic security monitoring and multiple SOCKS5 proxies.

## Project Structure

```
VPN-Setup/
├── ovpn/                  # Put your .ovpn and credentials*.txt files here
│   ├── *.ovpn           # ProtonVPN configuration files
│   ├── credentials.txt   # Account 1 (for 2 VPNs)
│   ├── credentials-2.txt # Account 2 (for 2 VPNs)
│   └── credentials-3.txt # Account 3 (for 2 VPNs)
├── config/               # Future config files
├── testing/             # Unit tests
├── debugging/            # Debug scripts
├── deployment/            # Security monitor scripts
├── docker/                # Docker mode (WARP+Proton) - NEW
│   ├── Dockerfile
│   ├── docker-compose.yml
│   ├── entrypoint.sh
│   ├── warp.sh
│   ├── proton.sh
│   ├── gen-compose.sh
│   └── make-warp.sh
└── setup.sh             # Installation script
```

## Quick Start

### For Bash Mode (Legacy)
```bash
# Prepare files:
cp ~/Downloads/*.ovpn ovpn/
echo "your_username" > ovpn/credentials.txt
echo "your_password" >> ovpn/credentials.txt

# Run setup
cd VPN-Setup
sudo ./setup.sh full
```

### For Docker Mode (v2 - WARP+Proton)
```bash
# 1. Install dependencies
sudo ./setup.sh full

# 2. Generate WARP configs (one Cloudflare WARP account per slot)
#    Creates warp/ directory with wg1.conf..wg12.conf
./make-warp.sh 12  # Creates warp/ directory with wg1.conf..wg12.conf

# 3. Start the system
sudo docker compose -f docker/docker-compose.yml up -d

# 4. Check status
sudo docker compose -f docker/docker-compose.yml ps
```

## Features

- **WARP+Proton mode**: Each VPN runs in its own network namespace with full isolation
- **Self-healing**: Docker restart policies + healthchecks
- **Zero host network impact**: No iptables/ip rules on host
- **Free**: Uses ProtonVPN free accounts + Cloudflare WARP
- **Scalable**: Add more slots with `./make-warp.sh N PORT`

## Troubleshooting

- If containers fail to start: check `docker compose logs`
- If proxy unreachable: verify WARP interface is up and OpenVPN tunnel established
- If network issues: check `/var/log/protonvpn/` for logs