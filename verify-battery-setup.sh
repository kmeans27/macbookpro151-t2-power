#!/usr/bin/env bash
# Quick health check for the MacBookPro15,1 power setup.
# Safe to run as user; avoids lspci / hyprctl systeminfo (they wake TB).
set -u

pass=0 warn=0 fail=0
ok()   { printf '  [ OK ] %s\n' "$*"; pass=$((pass+1)); }
note() { printf '  [INFO] %s\n' "$*"; }
warn() { printf '  [WARN] %s\n' "$*"; warn=$((warn+1)); }
bad()  { printf '  [FAIL] %s\n' "$*"; fail=$((fail+1)); }

check_file() {
  if [ -e "$1" ]; then ok "exists: $1"; else bad "missing: $1"; fi
}
check_active() {
  local kind=$1 unit=$2 state
  if [ "$kind" = user ]; then state=$(systemctl --user is-active "$unit" 2>/dev/null)
  else state=$(systemctl is-active "$unit" 2>/dev/null); fi
  if [ "$state" = active ]; then ok "$kind unit active: $unit"; else bad "$kind unit $unit is '${state:-unknown}'"; fi
}

echo "T2 MacBookPro15,1 power verification — $(date -Is)"
echo "Kernel: $(uname -r) | Omarchy: $(omarchy version 2>/dev/null || echo unknown) | linux-t2: $(pacman -Q linux-t2 2>/dev/null | awk '{print $2}')"
PROFILE=$(powerprofilesctl get 2>/dev/null || echo unknown)
echo "Profile: $PROFILE | AC online: $(cat /sys/class/power_supply/macsmc-ac/online 2>/dev/null) | Battery: $(cat /sys/class/power_supply/macsmc-battery/capacity 2>/dev/null)% $(cat /sys/class/power_supply/macsmc-battery/status 2>/dev/null)"
echo

echo "Kernel module overrides"
for m in thunderbolt i915 drm_display_helper acpi_call; do
  p=$(modinfo -n "$m" 2>/dev/null || true)
  if [ -n "$p" ] && [ -e "$p" ] && [[ $p == */updates/* ]]; then
    ok "$m: $p"
  else
    bad "$m override not loaded (modinfo -n: ${p:-none}); rebuild after a linux-t2 update (see README)"
  fi
done

echo
echo "Hardware power state"
if [ -e /sys/bus/pci/devices/0000:01:00.0 ]; then
  bad "dGPU 0000:01:00.0 still present (dgpu-off failed)"
else
  ok "dGPU 0000:01:00.0 absent (off)"
fi
for d in 0000:06:00.0 0000:07:00.0 0000:7c:00.0 0000:7d:00.0; do
  p=$(cat "/sys/bus/pci/devices/$d/power_state" 2>/dev/null || echo missing)
  if [ "$p" = D3cold ]; then ok "Thunderbolt $d D3cold"; else warn "Thunderbolt $d power_state=$p (D3cold expected with no USB-C device)"; fi
done

MAX_KHZ=$(sed -n 's/^MAX_KHZ=\([0-9]*\).*/\1/p' /etc/t2-cpu-cap.conf 2>/dev/null)
CAP=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq 2>/dev/null)
if [ "$PROFILE" = power-saver ]; then
  if [ -n "$MAX_KHZ" ] && [ "$CAP" = "$MAX_KHZ" ]; then ok "CPU cap ${CAP} kHz matches power-saver limit ${MAX_KHZ}"; else bad "CPU cap ${CAP} kHz != expected ${MAX_KHZ:-?} kHz for power-saver"; fi
else
  MAXCPU=$(cat /sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq 2>/dev/null)
  if [ -n "$MAXCPU" ] && [ "$CAP" = "$MAXCPU" ]; then ok "CPU cap $CAP kHz restored for $PROFILE"; else warn "CPU cap $CAP kHz for $PROFILE (expected ${MAXCPU:-max})"; fi
fi
THR=$(cat /sys/class/power_supply/macsmc-battery/charge_control_end_threshold 2>/dev/null)
if [ "$THR" = 90 ]; then ok "Charge ceiling 90%"; else bad "Charge ceiling is ${THR:-?}%, expected 90%"; fi

WIFI=""
for w in /sys/class/net/*/wireless; do
  [ -e "$w" ] || continue
  WIFI=${w%/wireless}; WIFI=${WIFI##*/}
  break
done
if [ -n "$WIFI" ] && command -v iw >/dev/null && iw dev "$WIFI" get power_save 2>/dev/null | grep -q 'Power save: on'; then
  ok "Wi-Fi powersave on ($WIFI)"
else
  warn "Wi-Fi powersave not confirmed on"
fi
if ip link show t2_ncm >/dev/null 2>&1; then ok "t2_ncm interface present"; else warn "t2_ncm interface missing"; fi

echo
echo "System/user services"
for u in dgpu-off.service t2-cpu-cap.service; do check_active system "$u"; done
if systemctl list-unit-files t2fanrd.service >/dev/null 2>&1 && systemctl list-unit-files t2fanrd.service | grep -q t2fanrd.service; then
  check_active system t2fanrd.service
else
  note "t2fanrd.service not installed (optional fan curve)"
fi
for u in t2-battery-tune.service t2-idle-dim.service librepods.service linux-t2-tb-check.timer linux-t2-tb-watch.timer; do check_active user "$u"; done
if pgrep -x swayidle >/dev/null; then ok "swayidle running"; else bad "swayidle not running"; fi

echo
echo "Configuration checks"
check_file /etc/udev/rules.d/99-t2-battery-limit.rules
check_file /etc/udev/rules.d/99-network-t2-ncm.rules
check_file /etc/systemd/logind.conf.d/40-lid-external-power-suspend.conf
check_file /etc/NetworkManager/conf.d/zz-wifi-powersave.conf
check_file /etc/NetworkManager/conf.d/99-network-t2-ncm.conf
check_file /etc/t2-cpu-cap.conf
check_file "$HOME/.local/bin/librepods"

LIDEP=$(systemd-analyze cat-config systemd/logind.conf 2>/dev/null | awk -F= '/^HandleLidSwitchExternalPower=/{v=$2} END{print v}')
if [ "$LIDEP" = suspend ]; then ok "Lid on AC effective action: suspend"; else warn "Lid on AC effective action: ${LIDEP:-unknown} (expected suspend)"; fi

if grep -lq 'media.autoplay.default' "$HOME"/.config/mozilla/firefox/*/user.js 2>/dev/null; then
  ok "Firefox battery prefs present (user.js)"
else
  bad "Firefox user.js missing battery prefs"
fi
if grep -q -- '--ozone-platform=wayland' "$HOME/.config/obsidian/user-flags.conf" 2>/dev/null; then
  ok "Obsidian Wayland GPU flags present"
else
  bad "Obsidian user-flags.conf missing Wayland flags"
fi

SHELLJ="$HOME/.config/omarchy/shell.json"
if [ -f "$SHELLJ" ]; then
  SCREEN=$(jq -r '.idle.screensaver // "missing"' "$SHELLJ" 2>/dev/null)
  LOCK=$(jq -r '.idle.lock // "missing"' "$SHELLJ" 2>/dev/null)
  if [ "$SCREEN" = 0 ]; then ok "shell.json idle.screensaver=0"; else warn "shell.json idle.screensaver=$SCREEN (expected 0)"; fi
  note "shell.json idle.lock=$LOCK (dynamic: 300 power-saver / 480 balanced)"
fi

OC="$HOME/.config/opencode/cli.json"
if [ -f "$OC" ]; then
  ANIM=$(jq -r 'if has("animations") then (.animations|tostring) else "unset" end' "$OC" 2>/dev/null)
  if [ "$PROFILE" = power-saver ]; then
    if [ "$ANIM" = false ]; then ok "OpenCode animations disabled in power-saver"; else bad "OpenCode animations=$ANIM in power-saver (expected false)"; fi
  else
    note "OpenCode animations=$ANIM (profile=$PROFILE)"
  fi
fi

HYPR=$(hyprctl -j getoption animations:enabled 2>/dev/null | jq -r 'if has("bool") then (.bool|tostring) else empty end' 2>/dev/null)
if [ -n "$HYPR" ]; then
  if [ "$PROFILE" = power-saver ]; then
    if [ "$HYPR" = false ]; then ok "Hyprland animations disabled in power-saver"; else bad "Hyprland animations=$HYPR in power-saver (expected false)"; fi
  else
    note "Hyprland animations=$HYPR (profile=$PROFILE)"
  fi
else
  warn "Could not query Hyprland animations (not in graphical session?)"
fi

echo
echo "Result: $pass ok, $warn warnings, $fail failures"
[ "$fail" -eq 0 ]
