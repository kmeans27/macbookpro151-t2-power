#!/usr/bin/env bash
# Read-only post-reboot verification for the KAIT2EN i915 overrides.
# Needs root for debugfs kernel logs; re-execs with sudo if needed.
set -u

if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  exec sudo "$0" "$@"
fi

echo "=== kernel and modules ==="
echo "kernel: $(uname -r)"
echo "i915: $(modinfo -n i915 2>/dev/null || echo missing)"
echo "i915 vermagic: $(modinfo -F vermagic i915 2>/dev/null || true)"
echo "drm_display_helper: $(modinfo -n drm_display_helper 2>/dev/null || echo missing)"
echo "drm_display_helper vermagic: $(modinfo -F vermagic drm_display_helper 2>/dev/null || true)"
echo "t2_apple_psr: $(cat /sys/module/i915/parameters/t2_apple_psr 2>/dev/null || echo missing)"
echo "t2_apple_psr_rearm: $(cat /sys/module/i915/parameters/t2_apple_psr_rearm 2>/dev/null || echo missing)"
echo "loaded i915 srcversion: $(cat /sys/module/i915/srcversion 2>/dev/null || true)"
echo "loaded drm_display_helper srcversion: $(cat /sys/module/drm_display_helper/srcversion 2>/dev/null || true)"

echo
echo "=== backlight ==="
for b in /sys/class/backlight/*; do
  [[ -d "$b" ]] || continue
  echo "$(basename "$b"): brightness=$(cat "$b/brightness" 2>/dev/null) actual=$(cat "$b/actual_brightness" 2>/dev/null) max=$(cat "$b/max_brightness" 2>/dev/null)"
done

echo
echo "=== PSR debugfs ==="
shopt -s nullglob
found=0
for f in /sys/kernel/debug/dri/0000:00:02.0/eDP-1/i915_psr_status \
         /sys/kernel/debug/dri/0000:00:02.0/eDP-1/i915_psr_sink_status \
         /sys/kernel/debug/dri/*/i915_edp_psr_status \
         /sys/kernel/debug/dri/*/i915_psr_status \
         /sys/kernel/debug/dri/*/i915_psr_sink_status \
         /sys/kernel/debug/dri/*/*/i915_psr_status \
         /sys/kernel/debug/dri/*/*/i915_psr_sink_status; do
  [[ -r "$f" ]] || continue
  echo "--- $f"
  cat "$f"
  found=1
done
if (( found == 0 )); then
  echo "No PSR status file found; mount debugfs or check DRM debugfs paths under /sys/kernel/debug/dri."
  find /sys/kernel/debug/dri -maxdepth 3 -iname '*psr*' 2>/dev/null || true
fi

echo
echo "=== kernel log (i915/gmux/PSR) ==="
journalctl -b -k --no-pager 2>/dev/null | grep -iE 'gmux|psr|panel self|i915.*(quirk|brightness)|restoring gmux|apple psr' | tail -40 || true

echo
echo "=== Thunderbolt + rails sanity ==="
echo "thunderbolt module: $(modinfo -n thunderbolt 2>/dev/null)"
for h in /sys/class/hwmon/hwmon*; do
  [[ "$(cat "$h/name" 2>/dev/null)" == macsmc_hwmon ]] || continue
  echo "POLR=$(awk '{printf "%.3f", $1/1000000}' "$h/power23_input" 2>/dev/null) W"
  echo "PORR=$(awk '{printf "%.3f", $1/1000000}' "$h/power30_input" 2>/dev/null) W"
  break
done
