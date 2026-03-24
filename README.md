# adguard-lxc-install

Bash script to create a Proxmox LXC container running [AdGuard Home](https://github.com/AdguardTeam/AdGuardHome).

## Requirements

- Proxmox VE host
- `bridge-utils` installed on the host (`apt install bridge-utils`)

## Usage

```bash
bash install.sh
```

You will be prompted for:

| Prompt | Description |
|---|---|
| Container ID | Unique numeric ID for the LXC container |
| Container Name | Hostname for the container |
| CPU Cores | Number of cores to allocate |
| Memory (MB) | RAM to allocate (default: 512) |
| Disk Size (GB) | Root filesystem size |
| DHCP or Static IP | Network configuration |
| Bridge | Host network bridge (e.g. `vmbr0`) |

The script will:

1. Download the latest Alpine Linux template from the Proxmox template repository
2. Create and start the LXC container
3. Install AdGuard Home via the official install script
4. Reboot the container

## After Installation

If using a static IP, browse to `http://<ip>:3000` to complete the AdGuard Home setup wizard.

If using DHCP, find the container's IP with:

```bash
pct exec <id> -- ip -4 -o addr show dev eth0
```
