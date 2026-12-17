# macbookpro151-t2-power

Battery/power tweaks for the 2018 15" MacBook Pro (**MacBookPro15,1**: T2,
i7-8750H, Radeon 555X/560X) running Omarchy/Arch on stock `linux-t2`.

Tested on Omarchy 4.6.1, `linux-t2` 7.3.6-arch1-5-t2, Hyprland 0.57.2, 21 %
brightness, 84 % battery health. Kernel/GPU and T2-specific tweaks assume this
hardware; user-space tweaks are more portable. Details:
[`docs/battery-performance.md`](docs/battery-performance.md),
[`docs/notes.md`](docs/notes.md), [`docs/patch-sources.md`](docs/patch-sources.md).

## Measured result

| Metric | Baseline | After |
|---|---|---|
| Active on battery | 13.8–16.9 W | 11.3–12.3 W median |
| Screen-on idle (21 %) | 13.48 W | 8.88 W |
| Runtime @ 80 % cap | 3.3–4.0 h | 4.4–4.8 h median (3.8–4.5 h mean) |
| Runtime @ 90 % cap | — | 5.0–5.4 h median (4.3–5.1 h mean) |
| S3 suspend | — | 0.39 W (0.53 %/h), ~1 s resume |

Final runs: light desktop+agent **11.32 W** median (12.00 mean); mixed
Firefox+Strata+agent **12.34 W** median (14.27 mean). Old active baseline was
measured before the kernel/TB/PSR/CPU fixes.

## What is included

| Directory | Fix | Effect |
|---|---|---|
| `dgpu-off/` | ACPI `PWRD(1)` + gmux + PCI remove for the Radeon dGPU | ~9.5 W saved |
| `kernel/thunderbolt-rtd3/` | KAIT2EN Titan Ridge RTD3 module override | both TB controllers D3cold; ~2 W rails saved |
| `kernel/i915-psr/` | PSR/TCON handshake + flush-exit + gmux brightness restore | ~0.8 W idle; brightness no longer resets to 80 % |
| `system/` | Wi-Fi powersave, T2 NCM unmanage, 90 % charge ceiling, lid-on-AC suspend, cmdline extras | −1.2 W idle, stops DHCP retries, preserves charge cap |
| `cpu-cap/` | event-driven 1.6 GHz cap in `power-saver` | ~5 % less energy/task (11 % slower all-core) |
| `user/` | idle dim (3/5 min) + lock (5/8 min), battery-only Hyprland/OpenCode animations off, screensaver off | cuts idle/pause drain |
| `user/librepods/` | 10 s bounded BLE scan for AirPods daemon | ~1.1 W when AirPods disconnected |
| `user/config/` | Firefox `user.js` (autoplay block, reduced motion, VA-API), Obsidian Wayland/GPU flags | removes hidden media/software-render CPU load |
| `tools/` | `verify-battery-setup.sh` at root, bench/audit helpers, measured runs | check after updates |
| `docs/` | performance report, gotchas, patch credits | reference |

Optional extras from the same machine: `system/optional/t2fand.conf` (fan curve
with `t2fanrd`), `system/limine/t2-mac.conf` (IOMMU/async/`deep` sleep cmdline),
and `extras/omarchy-power-history-fix/` (optional Omarchy UI hourly battery-history
fix; not a drain fix).

## Install

Prerequisites: Omarchy on Arch, matching `linux-t2` + `linux-t2-headers`,
`base-devel`, `zstd`, `dkms`, `acpi_call-dkms`, `jq`, `swayidle`,
`brightnessctl`, `iw`, `power-profiles-daemon`, and Omarchy's Limine tooling.
Run from the repo root; read `docs/notes.md` and each component README first.

```bash
sudo ./system/install.sh
sudo ./dgpu-off/install.sh              # rebuilds UKI with t2-dgpu + t2-mac cmdlines
sudo ./kernel/thunderbolt-rtd3/rebuild-module.sh
./kernel/i915-psr/build-modules.sh
sudo ./kernel/i915-psr/install-modules.sh
./user/install.sh                       # user scripts, units, Firefox/Obsidian configs
# reboot
./verify-battery-setup.sh
```

Notes:
- `dgpu-off/install.sh` and both kernel steps rebuild the boot image; one reboot
  at the end loads everything. Stock kernel modules stay as fallback if a
  patched module is missing or fails to build.
- `dgpu-off/install.sh` currently expects MacBookPro15,1 and Omarchy's
  `omarchy-boot-cmdline`/`omarchy-boot-rebuild`; check with `--check` first.
- After installing, set battery profile to `power-saver` (and optionally AC to
  `balanced`) with `omarchy powerprofiles set ...`.
- AirPods users: apply `user/librepods/` patch/rebuild manually
  (`user/librepods/README.md`).
- The 90 % charge cap is in `system/udev/99-t2-battery-limit.rules`; edit it
  there for 80/85/100.

## After a `linux-t2` update

Override modules are per kernel release. The stock kernel stays safe (~11 W
idle, no PSR/brightness restore) until you rebuild and reboot:

```bash
sudo ./kernel/thunderbolt-rtd3/rebuild-module.sh
./kernel/i915-psr/build-modules.sh
sudo ./kernel/i915-psr/install-modules.sh
# reboot
./verify-battery-setup.sh
```

If the kernel upstream version changed, `kernel/i915-psr/` needs its
`base/linux-<new>/` source snapshot refreshed (see its README); the Thunderbolt
script downloads the matching vanilla source automatically and stops safely if
the patch needs a rebase. `linux-t2-tb-check.timer` notifies once if
`acpi_call`, Thunderbolt, or i915 overrides are missing/pending reboot.

## Revert

Each component has a revert path:

- `sudo ./dgpu-off/revert.sh && sudo reboot`
- `sudo ./kernel/i915-psr/revert-i915.sh && sudo reboot`
- `sudo rm /usr/lib/modules/$(uname -r)/updates/thunderbolt.ko.zst && sudo depmod -a "$(uname -r)" && sudo limine-mkinitcpio linux-t2 && sudo reboot`
- `sudo ./cpu-cap/revert.sh`
- `systemctl --user disable --now t2-battery-tune t2-idle-dim && rm ~/.local/bin/t2-* ~/.config/systemd/user/t2-*.service` (also delete `~/.local/bin/linux-t2-tb-*` and timers if desired)
- `sudo rm /etc/udev/rules.d/99-t2-battery-limit.rules` (and set sysfs threshold)
- remove `~/.config/mozilla/firefox/*/user.js` (restart Firefox) or restore your backup.
- `user/install.sh` backs up existing Firefox/Obsidian configs with `.bak.<epoch>`.

## Measured with

`tools/battery-bench.py` samples `macsmc` rails/UPower once per second on
battery; `tools/power-audit.py` shows top processes/rails without root;
`tools/powertop-audit.sh` captures PowerTOP + state as root;
`./verify-battery-setup.sh` checks all services, module overrides, sysfs state
and configs after a reboot/update.
