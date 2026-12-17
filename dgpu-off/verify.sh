#!/usr/bin/env bash
# Read-only status check after the reboot. No root needed.
set -u

echo "== kernel cmdline"
tr ' ' '\n' < /proc/cmdline | grep -E 'force_igd|fbcon=|enable_guc|module_blacklist' || echo "(none of the dGPU parameters are present)"

echo "== internal panel"
for s in /sys/class/drm/card*-eDP-1/status; do
	[ -e "$s" ] || continue
	c=${s%/status}
	card=${c%-eDP-1}
	echo "${s%/status}: $(cat "$s")  [$(basename "$(readlink -f "$card/device")")]"
done

echo "== AMD dGPU"
if [ -e /sys/bus/pci/devices/0000:01:00.0 ]; then
	echo "still on the PCI bus, power_state=$(cat /sys/bus/pci/devices/0000:01:00.0/power_state 2>/dev/null)"
else
	echo "removed from the PCI bus (expected)"
fi

echo "== dgpu-off unit"
systemctl is-enabled dgpu-off.service 2>&1
systemctl is-active dgpu-off.service 2>&1
journalctl -t dgpu-off -b --no-pager 2>/dev/null | tail -8

echo "== battery"
B=/sys/class/power_supply/macsmc-battery
printf '%s W discharge, %s%% (%s)\n' \
	"$(( -$(cat "$B/power_now") / 1000000 ))" "$(cat "$B/capacity")" "$(cat "$B/status")"

echo "== compositor"
hyprctl monitors 2>/dev/null | sed -n '1,8p'
