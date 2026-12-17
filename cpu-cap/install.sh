#!/usr/bin/env bash
# Install the power-saver CPU max-frequency cap (event-driven, reversible).
set -euo pipefail
DIR=$(cd -- "$(dirname -- "$0")" && pwd -P)
if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  echo "Must run as root: sudo $0" >&2
  exit 1
fi
command -v dbus-monitor >/dev/null || { echo "dbus-monitor missing (install dbus)" >&2; exit 1; }

install -Dm0755 "$DIR/t2-cpu-cap" /usr/local/bin/t2-cpu-cap
install -Dm0644 "$DIR/t2-cpu-cap.service" /etc/systemd/system/t2-cpu-cap.service
if [[ ! -e /etc/t2-cpu-cap.conf ]]; then
  install -Dm0644 "$DIR/t2-cpu-cap.conf" /etc/t2-cpu-cap.conf
fi
systemctl daemon-reload
systemctl enable --now t2-cpu-cap.service
sleep 1
echo "Installed. Active profile: $(powerprofilesctl get 2>/dev/null || echo unknown)"
echo "CPU max freq: $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq 2>/dev/null) kHz"
echo "Config: /etc/t2-cpu-cap.conf (default MAX_KHZ=1600000); change then: sudo systemctl restart t2-cpu-cap"
echo "Revert: sudo $DIR/revert.sh"
