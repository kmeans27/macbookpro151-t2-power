#!/usr/bin/env bash
# Root helper: capture the PowerTOP report plus the state PowerTOP cannot show
# on this T2 Mac (macsmc rails, package C-state counters, TB/Wi-Fi states).
# Run with sudo; output goes to /var/log/t2-powertop-<timestamp>/.
set -euo pipefail
if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  echo "Must run as root: sudo $0 [seconds]" >&2
  exit 1
fi
secs=${1:-60}
out="/var/log/t2-powertop-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out"
chmod 755 "$out"

echo "Capturing PowerTOP for ${secs}s into $out ..."
powertop --time="$secs" --html="$out/powertop.html" >/dev/null 2>&1 || true
# Optional CSV (separate run; some PowerTOP builds allow only one report per run):
# powertop --time="$secs" --csv="$out/powertop.csv" >/dev/null 2>&1 || true

script_dir=$(cd -- "$(dirname -- "$0")" && pwd -P)
{
  echo "date=$(date -Is)"
  echo "kernel=$(uname -r)"
  echo "cmdline=$(cat /proc/cmdline)"
  echo "profile=$(powerprofilesctl get 2>/dev/null || true)"
  echo "cpu_max_khz=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq 2>/dev/null || true)"
  echo "epp=$(cat /sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference 2>/dev/null || true)"
  echo "wifi_ps=$(iw dev wlp3s0 get power_save 2>/dev/null || true)"
  echo "bt_discovering=$(bluetoothctl show 2>/dev/null | awk '/Discovering:/{print $2}')"
  for d in 06:00.0 07:00.0 7c:00.0 7d:00.0; do
    [[ -e /sys/bus/pci/devices/0000:$d/power_state ]] &&
      echo "tb_$d=$(cat /sys/bus/pci/devices/0000:$d/power_state 2>/dev/null)"
  done
  echo "--- macsmc rails + top processes (5s) ---"
  if [[ -n ${SUDO_USER:-} && -x "$script_dir/power-audit.py" ]]; then
    sudo -u "$SUDO_USER" "$script_dir/power-audit.py" 5 2>/dev/null || true
  elif [[ -x "$script_dir/power-audit.py" ]]; then
    "$script_dir/power-audit.py" 5 2>/dev/null || true
  fi
  echo "--- package C states ---"
  cat /sys/kernel/debug/pmc_core/package_cstate_show 2>/dev/null || echo "unavailable"
  echo "--- interrupts ---"
  cat /proc/interrupts
} > "$out/state.txt" 2>&1 || true

echo "Done: $out/powertop.html, $out/state.txt"
