#!/bin/bash

set -euo pipefail

# --- Input ---

read -p 'Container ID Number: ' number
[[ "$number" =~ ^[0-9]+$ ]] || { echo "Error: Container ID must be a number." >&2; exit 1; }

read -p 'Container Name: ' name

read -p 'CPU Cores: ' cpu
[[ "$cpu" =~ ^[0-9]+$ && "$cpu" -gt 0 ]] || { echo "Error: CPU Cores must be a positive integer." >&2; exit 1; }

read -p 'Memory in MB (default: 512): ' memory
memory="${memory:-512}"
[[ "$memory" =~ ^[0-9]+$ && "$memory" -gt 0 ]] || { echo "Error: Memory must be a positive integer." >&2; exit 1; }

read -p 'Disk Size in GB (e.g., 8): ' disk_size
[[ "$disk_size" =~ ^[1-9][0-9]*$ ]] || { echo "Error: Disk Size must be a positive integer." >&2; exit 1; }

read -p 'Use DHCP (yes/no): ' useDHCP
case "$useDHCP" in
    yes)
        ip='dhcp'
        use_dhcp=true
        ;;
    no)
        use_dhcp=false
        read -p 'Static IP Address (/CIDR) e.g. 192.168.1.20/24: ' ip
        [[ "$ip" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}/[0-9]{1,2}$ ]] \
            || { echo "Error: Invalid IP format. Expected: xxx.xxx.xxx.xxx/xx" >&2; exit 1; }
        read -p 'Default Gateway e.g. 192.168.1.1: ' gw
        [[ "$gw" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]] \
            || { echo "Error: Invalid gateway format." >&2; exit 1; }
        ;;
    *)
        echo "Error: Expected 'yes' or 'no'." >&2
        exit 1
        ;;
esac

# --- Bridge ---

command -v brctl >/dev/null \
    || { echo "Error: brctl not found. Install with: apt install bridge-utils" >&2; exit 1; }

bridge_output=$(brctl show)
echo "$bridge_output"
read -p 'Bridge name for container network (e.g., vmbr0): ' bridge
echo "$bridge_output" | awk 'NR>1 {print $1}' | grep -qw "$bridge" \
    || { echo "Error: Bridge '$bridge' not found." >&2; exit 1; }

# --- Template ---

echo "Updating Proxmox VE template list..."
pveam update

template_name=$(pveam available --section system | awk '/alpine-/ {print $2}' | sort -V | tail -n 1)

if [[ -n "$template_name" ]]; then
    echo "Downloading template: $template_name..."
    pveam download local "$template_name"
    echo "Template downloaded successfully."
else
    echo "No Alpine template found online. Checking local storage..."
    # pveam list local returns "local:vztmpl/<name>  <size>" — strip the prefix
    template_name=$(pveam list local | awk '/alpine-/ {print $1}' | sort -V | tail -n 1 | sed 's|local:vztmpl/||')
    [[ -n "$template_name" ]] || { echo "Error: No Alpine template found locally." >&2; exit 1; }
fi

echo "Using template: $template_name"

# --- Container creation ---

pct list | grep -qw "$number" \
    && { echo "Error: Container ID $number is already in use." >&2; exit 1; }

if $use_dhcp; then
    net0="name=eth0,ip=dhcp,bridge=${bridge}"
else
    net0="name=eth0,ip=${ip},gw=${gw},bridge=${bridge}"
fi

echo "Creating container '$name' (ID: $number)..."
pct create "$number" "local:vztmpl/${template_name}" \
    --rootfs "local-lvm:${disk_size}" \
    --ostype alpine \
    --hostname "$name" \
    --net0 "$net0" \
    --memory "$memory" \
    --cores "$cpu" \
    --unprivileged 1 \
    --cmode shell \
    --onboot 1
echo "Container created."

pct start "$number"
echo "Container started."

# --- Setup ---

echo "Installing packages..."
pct exec "$number" -- apk update
pct exec "$number" -- apk upgrade
pct exec "$number" -- apk add curl sudo bash openrc

echo "Installing AdGuard Home..."
pct exec "$number" -- bash -c \
    'curl -sSL https://raw.githubusercontent.com/AdguardTeam/AdGuardHome/master/scripts/install.sh | sh -s -- -v'

pct reboot "$number"
echo "Container rebooted."

# --- Done ---

if $use_dhcp; then
    echo "Container is using DHCP. Find its IP with:"
    echo "  pct exec $number -- ip -4 -o addr show dev eth0"
else
    plain_ip="${ip%%/*}"
    echo "Browse to http://${plain_ip}:3000 to complete AdGuard Home setup."
fi

echo "Done! AdGuard Home container '$name' (ID: $number) created successfully."
