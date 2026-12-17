#!/usr/bin/env bash
# Install system config for the MacBookPro15,1 power setup (run as root).
set -euo pipefail
DIR=$(cd -- "$(dirname -- "$0")" && pwd -P)

if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  echo "Must run as root: sudo $0" >&2
  exit 1
fi

install -d /etc/udev/rules.d /etc/NetworkManager/conf.d /etc/systemd/logind.conf.d /etc/limine-entry-tool.d

install -m0644 "$DIR/udev/99-t2-battery-limit.rules" /etc/udev/rules.d/
install -m0644 "$DIR/udev/99-network-t2-ncm.rules" /etc/udev/rules.d/
install -m0644 "$DIR/NetworkManager/conf.d/zz-wifi-powersave.conf" /etc/NetworkManager/conf.d/
install -m0644 "$DIR/NetworkManager/conf.d/99-network-t2-ncm.conf" /etc/NetworkManager/conf.d/
install -m0644 "$DIR/logind/40-lid-external-power-suspend.conf" /etc/systemd/logind.conf.d/
install -m0644 "$DIR/limine/t2-mac.conf" /etc/limine-entry-tool.d/t2-mac.conf

# Optional fan curve, only when t2fanrd is installed and no config exists.
if command -v pacman >/dev/null && pacman -Q t2fanrd >/dev/null 2>&1 && [[ ! -e /etc/t2fand.conf ]]; then
  install -m0644 "$DIR/optional/t2fand.conf" /etc/t2fand.conf
  systemctl restart t2fanrd 2>/dev/null || true
fi

udevadm control --reload
udevadm trigger --action=add /sys/class/power_supply/macsmc-battery || true
systemctl reload NetworkManager 2>/dev/null || true
systemctl kill -s HUP systemd-logind

echo "Installed udev, NetworkManager, logind and Limine cmdline configs."
echo "Charge ceiling now: $(cat /sys/class/power_supply/macsmc-battery/charge_control_end_threshold 2>/dev/null)%"
echo "Next: dgpu-off/install.sh rebuilds the boot image (includes t2-mac.conf and t2-dgpu)."
echo "If not installing dgpu-off, run: sudo omarchy-boot-rebuild (or limine-mkinitcpio linux-t2), then reboot."
