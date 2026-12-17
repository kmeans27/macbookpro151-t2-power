#!/bin/sh
# Wait for one suspend/resume cycle, then dump what happened.
set -u
start=$(date +%s)
seen=0
i=0
while [ "$i" -lt 360 ]; do
	if journalctl -k -b --since "@$start" --no-pager 2>/dev/null |
		grep -q 'PM: suspend exit'; then
		seen=1
		break
	fi
	i=$((i + 1))
	sleep 5
done

echo "=== monitor: $([ "$seen" = 1 ] && echo 'suspend/resume seen' || echo 'no suspend within 30 min')"
echo "=== PM"
journalctl -k -b --since "@$start" --no-pager 2>/dev/null |
	grep -E 'PM: suspend|PM: resume|Freezing|Thawing|Restarting tasks' | tail -30
echo "=== errors since start"
journalctl -k -b --since "@$start" --no-pager 2>/dev/null |
	grep -Ei 'amdgpu|i915.*(error|fail)|apple_gmux|pcieport|thunderbolt.*(error|fail)|snd_hda' | tail -20
echo "=== dgpu-off since start"
journalctl -t dgpu-off -b --since "@$start" --no-pager 2>/dev/null | tail -10
echo "=== state after resume"
if [ -e /sys/bus/pci/devices/0000:01:00.0 ]; then
	echo "dGPU PRESENT"
else
	echo "dGPU absent"
fi
for s in /sys/class/drm/card*-eDP-1/status; do
	c=${s%/status}
	card=${c%-eDP-1}
	echo "panel: $(cat "$s") [$(basename "$(readlink -f "$card/device")")]"
done
B=/sys/class/power_supply/macsmc-battery
printf 'battery: %s W, %s%% (%s)\n' "$(( -$(cat "$B/power_now") / 1000000 ))" \
	"$(cat "$B/capacity")" "$(cat "$B/status")"
uptime
