#!/bin/bash
# Detached idle battery measurement for the i915 PSR / brightness test.
# Run as root via: systemd-run --system --unit=k2-i915-bench --collect /path/bench.sh <label>
set -u
label=${1:-i915}
out="/tmp/k2-i915-$label.txt"
exec > >(tee "$out") 2>&1
chmod 644 "$out" 2>/dev/null || true
AC=/sys/class/power_supply/macsmc-ac/online
BAT=/sys/class/power_supply/macsmc-battery
H=$(for h in /sys/class/hwmon/hwmon*; do [ "$(cat $h/name 2>/dev/null)" = macsmc_hwmon ] && echo $h; done | head -1)
pcs=/sys/kernel/debug/pmc_core/package_cstate_show
psr=$(find /sys/kernel/debug/dri -name 'i915_edp_psr_status' 2>/dev/null | head -1)
echo "=== i915 bench [$label] $(date -Is) ==="
echo "kernel=$(uname -r)"
echo "i915=$(modinfo -n i915 2>/dev/null)"
echo "srcversion=$(cat /sys/module/i915/srcversion 2>/dev/null)"
echo "t2_apple_psr=$(cat /sys/module/i915/parameters/t2_apple_psr 2>/dev/null)"
echo "brightness=$(cat /sys/class/backlight/gmux_backlight/brightness 2>/dev/null) actual=$(cat /sys/class/backlight/gmux_backlight/actual_brightness 2>/dev/null)"
echo "waiting up to 180s for charger unplug..."
for i in $(seq 1 180); do
  [ "$(cat $AC 2>/dev/null)" = 0 ] && break
  sleep 1
done
if [ "$(cat $AC 2>/dev/null)" != 0 ]; then echo "ABORT: still on AC"; exit 0; fi
echo "unplugged/battery at $(date +%T); settling 15s"
sleep 15
[ -n "$psr" ] && { echo "--- PSR before"; cat "$psr"; }
cp "$pcs" "/tmp/k2-i915-$label-pcs-before" 2>/dev/null || true
cp /sys/kernel/debug/pmc_core/ltr_show "/tmp/k2-i915-$label-ltr-before" 2>/dev/null || true
: > "/tmp/k2-i915-$label.raw"
start=$(date +%s)
for i in $(seq 1 60); do
  now=$(date +%s)
  echo "$now $(cat $BAT/power_now 2>/dev/null) $(cat $H/power23_input 2>/dev/null) $(cat $H/power30_input 2>/dev/null) $(cat $H/power20_input 2>/dev/null) $(cat $H/power36_input 2>/dev/null) $(cat $H/power4_input 2>/dev/null) $(cat $H/power5_input 2>/dev/null) $(cat $H/power6_input 2>/dev/null)" >> "/tmp/k2-i915-$label.raw"
  sleep 1
done
end=$(date +%s)
cp "$pcs" "/tmp/k2-i915-$label-pcs-after" 2>/dev/null || true
cp /sys/kernel/debug/pmc_core/ltr_show "/tmp/k2-i915-$label-ltr-after" 2>/dev/null || true
[ -n "$psr" ] && { echo "--- PSR after"; cat "$psr"; }
python3 - "$label" "$start" "$end" <<'PY'
import sys, statistics, re
label, start, end = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
rows = []
for l in open(f'/tmp/k2-i915-{label}.raw'):
    f = l.split()
    if len(f) >= 9:
        rows.append([int(x) for x in f])
def stat(idx, name, scale=1e6, sign=1):
    v = [sign * r[idx] / scale for r in rows]
    print(f"{name}: median={statistics.median(v):.3f} mean={statistics.mean(v):.3f} min={min(v):.3f} max={max(v):.3f}")
stat(1, "battery_draw_W", 1e6, -1)
stat(2, "POLR_W", 1e6, 1)
stat(3, "PORR_W", 1e6, 1)
stat(4, "PG0R_W", 1e6, 1)
stat(5, "PSTR_W", 1e6, 1)
stat(6, "PCPC_cores_W", 1e6, 1)
stat(7, "PCPG_gfx_W", 1e6, 1)
stat(8, "PC0R_cpu_high_W", 1e6, 1)
print("rails_sum_median:", round(statistics.median([r[2]/1e6 for r in rows]) + statistics.median([r[3]/1e6 for r in rows]), 3), "W")
print("sample_count:", len(rows), "elapsed_s:", end - start)
def parse(p):
    d = {}
    try:
        for l in open(p):
            m = re.match(r'(Package C\d+)\s*:\s*(\d+)', l)
            if m:
                d[m.group(1)] = int(m.group(2))
    except FileNotFoundError:
        pass
    return d
a, b = parse(f'/tmp/k2-i915-{label}-pcs-before'), parse(f'/tmp/k2-i915-{label}-pcs-after')
el = max(1, end - start)
print("package C-state delta over", el, "s:")
for k in sorted(a, key=lambda x: int(x.split('C')[1])):
    d = b.get(k, 0) - a.get(k, 0)
    print(f"  {k}: delta={d} ({100*d/(el*1e6):.1f}% assuming us) total={b.get(k, 0)}")
PY
echo "=== status ==="
echo "ac=$(cat $AC) cap=$(cat $BAT/capacity)% status=$(cat $BAT/status)"
echo "brightness=$(cat /sys/class/backlight/gmux_backlight/brightness 2>/dev/null) actual=$(cat /sys/class/backlight/gmux_backlight/actual_brightness 2>/dev/null)"
for d in 00:01.1 00:01.2 06:00.0 07:00.0 7c:00.0 7d:00.0; do p=/sys/bus/pci/devices/0000:$d; [ -e "$p" ] && echo "$d $(cat $p/power_state 2>/dev/null) $(cat $p/power/runtime_status 2>/dev/null)"; done
echo "=== i915 errors during measurement ==="
journalctl -b -k --since "@$((start-20))" --no-pager -o short-iso 2>/dev/null | grep -iE 'i915|psr|gmux|drm' | grep -iE 'err|fail|timeout|warn|flicker|underrun' | tail -15
if command -v notify-send >/dev/null 2>&1; then
  u=$(getent passwd 1000 | cut -d: -f1)
  if [ -n "$u" ] && [ -d /run/user/1000 ]; then
    runuser -u "$u" -- env XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus \
      notify-send -a "T2 bench" "Idle bench finished ($label)" "Results: $out" >/dev/null 2>&1 || true
  fi
fi
