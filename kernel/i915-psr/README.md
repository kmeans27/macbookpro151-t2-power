# KAIT2EN i915 display patches — PSR + brightness

Patches in `patches/series`, applied to the T2-patched Linux 7.3.6 i915/display source snapshot in `base/linux-7.3.6/` and built against installed `linux-t2-headers`:

1. `0001-drm-dp-allow-psr-on-apple-panels.patch` — removes the blanket `DP_DPCD_QUIRK_NO_PSR` for Apple eDP panels.
2. `0002-drm-i915-psr-apple-tcon-handshake.patch` — Apple Banksia TCON vendor sequence + 0x4d4 frame trigger, no CRC verification. Module param `i915.t2_apple_psr` (default 1; 0 disables handshake).
3. `0003-drm-i915-psr-apple-tcon-flush-exit.patch` — **axxapy fix** (<https://gist.github.com/axxapy/827a5cc249492fa201feb4b839c56745>): on frontbuffer flush (`DIRTYFB`: fbcon, Plymouth, LUKS prompt) call `intel_psr_exit()` instead of `CURSURFLIVE` single-frame update, so boot/console screens are visible with PSR on from boot. Optional `t2_apple_psr_rearm` (default 0) re-sends 0x4d4 after re-activation.
4. `0004-drm-i915-backlight-restore-the-gmux-brightness-on-T2-MacBook-Pros.patch` — KAIT2EN patch, context rebased for 7.3.6: after panel enable, restores cached `gmux_backlight` brightness (fixes 80 % brightness jump after lock/login/resume). Looks up `gmux_backlight` by name, so stock `apple_gmux` works.

## Current state (2026-12-14)

Built and installed for 7.3.6-arch1-5-t2 as overrides in `/usr/lib/modules/<release>/updates/{i915,drm_display_helper}.ko.zst`. Verified after boot: PSR1 enabled, sink status 0x3 active, error 0x0; `gmux_backlight brightness=actual=13762`; no i915/PSR errors. Out-of-tree unsigned modules taint kernel as expected.

## Build / install / verify / revert

```bash
# build as user (writes ./work and ./dist)
./kernel/i915-psr/build-modules.sh

# install overrides + rebuild UKI (root)
sudo ./kernel/i915-psr/install-modules.sh
# reboot

# verify after reboot (debugfs needs root)
sudo ./kernel/i915-psr/verify-after-reboot.sh

# optional detached battery bench (unplug charger when prompted)
sudo systemd-run --system --unit=k2-i915-bench --collect \
  ./kernel/i915-psr/bench.sh i915
```

## After a linux-t2 update

Overrides are per kernel release; a new kernel safely falls back to stock i915. To restore PSR/brightness:

1. If the upstream version changed, refresh `base/linux-<new>/` from the matching T2-patched source: `drivers/gpu/drm/i915`, `drivers/gpu/drm/display`, and `drivers/platform/x86/intel_ips.h` (no build artifacts).
2. `build-modules.sh` (aborts before changing anything if a patch needs rebasing), then `sudo install-modules.sh` and reboot.

The daily `linux-t2-tb-check` timer warns when either override is missing or pending reboot.

## Recovery

- Flicker/black screen: boot with `i915.t2_apple_psr=0` (brightness fix stays).
- Revert to stock modules: `sudo ./kernel/i915-psr/revert-i915.sh && reboot`.

Build metadata/hashes: `dist/build-info.txt`; log: `work/build.log`.
