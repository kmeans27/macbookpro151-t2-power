# Thunderbolt runtime power-off (module override)

Patch: `titan-ridge-rtd3.patch` — KAIT2EN `patches/runtime/thunderbolt/0001-thunderbolt-add-Titan-Ridge-and-Ice-Lake-RTD3-on-Apple-T2-Macs.patch` (Nov 2026).

Installed as `/usr/lib/modules/<release>/updates/thunderbolt.ko.zst` for stock `linux-t2`. Stock module stays untouched; if the override is missing/broken Thunderbolt simply stays powered (~11 W idle instead of ~9 W).

## How it works

Registers `thunderbolt-apple-power` on root ports `00:01.1` and `00:01.2` (replacing `pcieport`), keeps bridges in D0, and when NHI + xHCI are idle and no USB device is on that controller runs the macOS sequence: `RTPC(0)` → ACPI `_PS3` → rails off. On plug/access/wake it restores via `RTPC(1)` → `_PS0` → config/bus restore. Root ports show D3hot (`_PS3`); NHI/xHCI (`06/07/7c/7d`) end D3cold. One-time `xHC error in resume ... Reinit` on wake from power-off is expected.

## Verified (2026-12-14)

- Both controllers D3cold ~10–30 s after boot; rails ~2.7 W (POLR ~1.7 + PORR ~1.0) vs ~6.2 W stock; idle median 9.72 W pre-PSR (8.88 W with PSR/display fixes).
- Charger plug/unplug, USB-C hub/card reader/SSD hotplug, lock/unlock: OK; only the used controller wakes, powers off ~2 s after unplug.
- S3 suspend/resume (battery, lid): ~1 s resume, EC unblocked, dGPU re-parked, TB returns D3cold; no ring/HC/power-state errors.
- A USB device on buses 3–6 legitimately keeps that controller on (watcher skips TB alert).

## Rebuild after linux-t2 update

```bash
sudo ./kernel/thunderbolt-rtd3/rebuild-module.sh
# reboot
```

Uses cached `../linux-<upstream>.tar.xz` (or downloads from kernel.org with sha256 check), applies patch to vanilla `drivers/thunderbolt`, builds against installed headers, installs override, runs `limine-mkinitcpio linux-t2`. If patch/build fails, nothing is installed. The daily check notifies if missing or pending reboot. Also rebuild the display overrides (`../i915-psr/README.md`) after a kernel update.

## Revert

```bash
sudo rm /usr/lib/modules/$(uname -r)/updates/thunderbolt.ko.zst
sudo depmod -a "$(uname -r)"
sudo limine-mkinitcpio linux-t2
# reboot
```
