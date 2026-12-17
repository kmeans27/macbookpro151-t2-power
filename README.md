# macbookpro151-t2-power

Battery/power tweaks for the 2018 15" MacBook Pro (**MacBookPro15,1**: T2,
i7-8750H, Radeon 555X/560X) running Omarchy/Arch on stock `linux-t2`.

Tested on Omarchy 4.6.1, `linux-t2` 7.3.6-arch1-5-t2, Hyprland 0.57.2, 21 %
brightness, 84 % battery health. Kernel/GPU and T2-specific tweaks assume this
hardware; user-space tweaks are more portable. Details:
[`docs/battery-performance.md`](docs/battery-performance.md),
[`docs/notes.md`](docs/notes.md), [`docs/patch-sources.md`](docs/patch-sources.md).

## Measured result — and what the baselines actually included

The measurements were taken over several days, not in one controlled A/B run:

| Stage | Already active | Draw |
|---|---|---|
| Dec 14 idle series, start | **dGPU already off** (Dec 11) + fan tweaks; Chrome/agent idle | 13.48 W |
| + Wi-Fi powersave | above | 12.29 W |
| + Thunderbolt RTD3 | above | 9.72 W |
| + i915 PSR/gmux + 1.8 GHz cap | above | 8.88 W |
| Dec 15 real-world active sessions | dGPU off, TB RTD3, PSR/gmux, Wi-Fi powersave, 1.8 GHz cap | 13.8–16.9 W |
| Dec 16 final runs (60–90 s) | all above + 1.6 GHz cap, Firefox/AirPods/OpenCode/Obsidian/idle tweaks | **11.3–12.3 W median** (12.0–14.3 W mean) |
| Overnight S3 (12 h 42 min) | all | **0.39 W** (0.53 %/h), ~1 s resume |

So **13.48 W is not a stock baseline**: the dGPU was already off. dGPU-off is
a rail-measured ~9.5 W win (PG0R ~9.5 W on → ~0.05 W off); the Dec 11
pre-dGPU-off desktop note was ~17 W, not a controlled A/B. Likewise the
13.8–16.9 W active baseline was measured **after** the kernel/GPU/TB/Wi-Fi
fixes, before the Dec 16 round of user-space changes. The Dec 16 final runs are
short real-use samples, not identical workloads to the Dec 15 sessions.

Runtime at the 80 % charge cap: final **4.4–4.8 h median** (3.8–4.5 h mean)
vs ~3.2–3.9 h at the old 13.8–16.9 W draw. At 90 % cap: **5.0–5.4 h median**
(4.3–5.1 h mean). Component-level A/B numbers are in
[`docs/battery-performance.md`](docs/battery-performance.md).

## What is included

| Path | Fix | Measured / reason |
|---|---|---|
| `dgpu-off/` | ACPI `PWRD(1)` + gmux + PCI remove for Radeon dGPU | ~9.5 W saved (biggest single win) |
| `kernel/thunderbolt-rtd3/` | KAIT2EN Titan Ridge RTD3 module override | both TB controllers D3cold; ~2 W rails saved |
| `kernel/i915-psr/` | PSR/TCON handshake + flush-exit + gmux brightness restore | ~0.8 W idle; brightness no longer resets to 80 % |
| `system/NetworkManager/conf.d/zz-wifi-powersave.conf` | Wi-Fi powersave (`wifi.powersave=3`) | −1.2 W idle |
| `system/NetworkManager/conf.d/99-network-t2-ncm.conf`, `system/udev/99-network-t2-ncm.rules` | rename and unmanage T2 NCM Ethernet | stops endless DHCP retries |
| `system/udev/99-t2-battery-limit.rules` | 90 % charge ceiling via sysfs udev rule | ~+6.6 Wh usable vs 80 % |
| `system/logind/40-lid-external-power-suspend.conf` | suspend on lid close on AC too | overrides Omarchy's AC-lid ignore |
| `system/limine/t2-mac.conf` | IOMMU/async/`deep` sleep cmdline drop-in | T2 suspend stability + deep S3 |
| `cpu-cap/` | event-driven 1.6 GHz cap in `power-saver` | ~5 % less energy/task (11 % slower all-core) |
| `user/` | idle dim (3/5 min) + lock (5/8 min), battery-only Hyprland/OpenCode animations off, screensaver off | cuts idle/pause drain; OpenCode redraw 1.97 % vs 10.33 % core |
| `user/librepods/` | 10 s bounded BLE scan patch + service + `install.sh` for AirPods daemon | ~1.1 W when AirPods disconnected |
| `user/config/firefox-user.js` | Firefox autoplay/muted-loop block, reduced motion, VA-API | removes hidden media loop at 25–33 % of a core |
| `user/config/obsidian-user-flags.conf` | Obsidian Wayland/GPU flags (drop `-disable-gpu`) | lower CPU load; GPU process on i915 |
| `system/optional/t2fand.conf` | optional fan curve with `t2fanrd` | thermal/noise; not a drain fix |
| `extras/omarchy-power-history-fix/` | optional Omarchy hourly battery-history UI fix | cosmetic; not a drain fix |

Tested and **not** included: Bluetooth off (−0.18 W), `no_turbo=1` (−0.09 W),
C1/C1E disable (harmful +9.6 W), forced ASPM, and the 27-patch KAIT2EN
wireless/BT series (−0.20 W, reverted). Details in
[`docs/battery-performance.md`](docs/battery-performance.md).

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
- `dgpu-off/install.sh` expects MacBookPro15,1 and Omarchy's
  `omarchy-boot-cmdline`/`omarchy-boot-rebuild`; check with `--check` first.
- After installing, set battery profile to `power-saver` (and optionally AC to
  `balanced`) with `omarchy powerprofiles set ...`.
- AirPods users: run `./user/librepods/install.sh` (applies the BLE scan patch,
  rebuilds `librepods`, installs unit/binary), then restart `librepods.service`.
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
