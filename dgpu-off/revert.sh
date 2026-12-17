#!/usr/bin/env bash
# Undo everything install.sh did. Run as root, then reboot.
set -euo pipefail

(( EUID == 0 )) || { echo "run as root: sudo $0" >&2; exit 1; }

omarchy-boot-cmdline unset t2-dgpu || true
rm -f /etc/mkinitcpio.conf.d/00-t2-dgpu.conf
rm -f /etc/modprobe.d/t2-gpu-order.conf
systemctl disable --now dgpu-off.service 2>/dev/null || true
rm -f /etc/systemd/system/dgpu-off.service
rm -f /usr/local/bin/dgpu-off
rm -f /usr/lib/systemd/system-sleep/dgpu-off
systemctl daemon-reload
omarchy-boot-rebuild

echo "Reverted. Reboot to put the AMD GPU back in charge of the panel."
echo "acpi_call/dkms are left installed; remove them with: pacman -Rns acpi_call-dkms dkms"
