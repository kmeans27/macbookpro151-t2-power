#!/usr/bin/env bash
# Root diagnostics after installing the patched i915 modules.
# Read-only; writes nothing except output to stdout.
set -u

echo "=== i915 diagnostics $(date -Is) ==="
echo "boot: $(uptime -s) / uptime: $(uptime -p)"
echo "kernel: $(uname -r)"
echo "cmdline: $(cat /proc/cmdline)"
echo
echo "=== modules ==="
echo "i915: $(modinfo -n i915)"
echo "i915 loaded srcversion: $(cat /sys/module/i915/srcversion 2>/dev/null)"
echo "i915 disk srcversion: $(modinfo -F srcversion /usr/lib/modules/$(uname -r)/updates/i915.ko.zst 2>/dev/null)"
echo "drm_display_helper: $(modinfo -n drm_display_helper)"
echo "drm_display_helper loaded srcversion: $(cat /sys/module/drm_display_helper/srcversion 2>/dev/null)"
echo "drm_display_helper disk srcversion: $(modinfo -F srcversion /usr/lib/modules/$(uname -r)/updates/drm_display_helper.ko.zst 2>/dev/null)"
echo "t2_apple_psr: $(cat /sys/module/i915/parameters/t2_apple_psr 2>/dev/null)"
echo
echo "=== backlight ==="
for b in /sys/class/backlight/*; do
  [[ -d "$b" ]] || continue
  echo "$(basename "$b"): brightness=$(cat "$b/brightness" 2>/dev/null) actual=$(cat "$b/actual_brightness" 2>/dev/null) max=$(cat "$b/max_brightness" 2>/dev/null)"
done
echo
echo "=== PSR debugfs ==="
found=0
while IFS= read -r f; do
  echo "--- $f"
  cat "$f" 2>/dev/null
  found=1
done < <(find /sys/kernel/debug/dri -maxdepth 3 -type f -iname '*psr*' 2>/dev/null | sort)
if (( found == 0 )); then
  echo "no PSR debugfs files found"
  find /sys/kernel/debug/dri -maxdepth 3 -type f 2>/dev/null | head -40
fi
echo
echo "=== package C-states (debugfs) ==="
cat /sys/kernel/debug/pmc_core/package_cstate_show 2>/dev/null || echo "missing"
echo
echo "=== pstore ==="
ls -la /sys/fs/pstore 2>/dev/null || true
for f in /sys/fs/pstore/*; do
  [[ -f "$f" ]] || continue
  echo "--- $f"
  head -c 16000 "$f" 2>/dev/null
  echo
done
echo
echo "=== boot files ==="
ls -la /boot 2>/dev/null | head -30
ls -la /boot/EFI/Linux 2>/dev/null || true
ls -la /boot/loader/entries 2>/dev/null || true
echo
echo "=== kernel log: i915 / PSR / gmux / errors this boot ==="
journalctl -b -k --no-pager 2>/dev/null | grep -iE 'i915|psr|gmux|drm_display|panel|underrun|flicker|hang|timeout|error|warn|fail' | head -200
echo
echo "=== previous boot end (shutdown) ==="
journalctl -b -1 --no-pager -o short-iso 2>/dev/null | tail -60
