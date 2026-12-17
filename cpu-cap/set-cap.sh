#!/usr/bin/env bash
# Optional root helper: change the power-saver CPU cap (default 1600000 kHz).
# Run: sudo ./cpu-cap/set-cap.sh [khz]
set -euo pipefail
if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  echo "Must run as root: sudo $0 [khz]" >&2
  exit 1
fi
khz=${1:-1600000}
printf 'MAX_KHZ=%s\n' "$khz" > /etc/t2-cpu-cap.conf
systemctl restart t2-cpu-cap
sleep 0.5
echo "power-saver cap now: $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq) kHz"
