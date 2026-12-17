#!/usr/bin/env bash
# Remove the power-saver CPU cap and restore the hardware maximum frequency.
set -euo pipefail
DIR=$(cd -- "$(dirname -- "$0")" && pwd -P)
if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  echo "Must run as root: sudo $0" >&2
  exit 1
fi
systemctl disable --now t2-cpu-cap.service 2>/dev/null || true
rm -f /etc/systemd/system/t2-cpu-cap.service /usr/local/bin/t2-cpu-cap /etc/t2-cpu-cap.conf
systemctl daemon-reload
for f in /sys/devices/system/cpu/cpufreq/policy*/scaling_max_freq; do
  max=$(cat "${f%scaling_max_freq}cpuinfo_max_freq" 2>/dev/null)
  [ -n "$max" ] && echo "$max" > "$f" 2>/dev/null || true
done
echo "Removed t2-cpu-cap. CPU max freq: $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq 2>/dev/null) kHz"
