# macbookpro151-t2-power

Power tweaks for **MacBookPro15,1** (2018 15" T2 MacBook Pro, i7-8750H,
Radeon 555X/560X) on Omarchy/Arch with stock `linux-t2`.
Tested on Omarchy 4.6.1, `linux-t2` 7.3.6-arch1-5-t2, Hyprland 0.57.2, 21 % brightness.

## Results (battery)

| Metric | Result |
|---|---|
| Screen-on idle (21 %) | 13.48 W → **8.88 W** |
| Active on battery | 13.8–16.9 W → **11.3–12.3 W median** (12.0–14.3 W mean) |
| Runtime @ 80 % cap | **4.4–4.8 h median** (3.8–4.5 h mean) |
| Runtime @ 90 % cap | **5.0–5.4 h median** (4.3–5.1 h mean) |
| S3 suspend | **0.39 W** (0.53 %/h), ~1 s resume |

Baselines are not stock: dGPU was already off for 13.48 W (dGPU-off alone
saves ~9.5 W); the Dec 15 active baseline already had dGPU/TB/PSR/Wi-Fi/1.8 GHz
fixes; Dec 16 runs are 60–90 s samples. Details: `docs/battery-performance.md`.

## Included

| Path | Fix |
|---|---|
| `dgpu-off/` | Radeon dGPU off via ACPI/gmux/PCI remove (~9.5 W) |
| `kernel/thunderbolt-rtd3/` | Thunderbolt RTD3 override: both controllers D3cold (~2 W rails) |
| `kernel/i915-psr/` | PSR/TCON/flush-exit + gmux brightness restore (~0.8 W) |
| `system/NetworkManager/conf.d/zz-wifi-powersave.conf` | Wi-Fi powersave (−1.2 W) |
| `system/NetworkManager/conf.d/99-network-t2-ncm.conf`, `system/udev/99-network-t2-ncm.rules` | T2 NCM rename + unmanage |
| `system/udev/99-t2-battery-limit.rules` | 90 % charge ceiling |
| `system/logind/40-lid-external-power-suspend.conf` | Suspend on lid close on AC too |
| `system/limine/t2-mac.conf` | Deep S3 / IOMMU / async cmdline |
| `cpu-cap/` | 1.6 GHz cap in `power-saver` (~5 % less energy/task) |
| `user/bin/t2-idle-dim*`, `user/systemd/t2-idle-dim.service` | Auto-dim 50% after 3 min (power-saver) / 5 min, lock 5/8 min, restore on activity, screensaver off |
| `user/bin/t2-battery-tune`, `user/systemd/t2-battery-tune.service` | Battery-only Hyprland + OpenCode animations off |
| `user/librepods/` | AirPods daemon 10 s bounded BLE scan (~1.1 W disconnected) |
| `user/config/firefox-user.js` | Firefox autoplay/reduced-motion/VA-API |
| `user/config/obsidian-user-flags.conf` | Obsidian Wayland/GPU flags |
| `tools/` | Bench/audit helpers + measured JSON results |
| `docs/` | Performance report, notes, patch credits |
| `verify-battery-setup.sh` | Post-update/reboot check |

Optional: `system/optional/t2fand.conf` (fan curve),
`extras/omarchy-power-history-fix/` (UI history fix). Tested/rejected tweaks
(wireless/BT series, Bluetooth off, C1E disable, etc.) are listed in
`docs/battery-performance.md`.

## Install

Needs matching `linux-t2` + `linux-t2-headers`, `base-devel`, `zstd`, `dkms`,
`acpi_call-dkms`, `jq`, `swayidle`, `brightnessctl`, `iw`, `power-profiles-daemon`.

```bash
sudo ./system/install.sh
sudo ./dgpu-off/install.sh              # rebuilds UKI
sudo ./kernel/thunderbolt-rtd3/rebuild-module.sh
./kernel/i915-psr/build-modules.sh
sudo ./kernel/i915-psr/install-modules.sh
./user/install.sh
# reboot
./verify-battery-setup.sh
```

- One reboot loads everything; stock modules stay as fallback if a patched module is missing.
- `dgpu-off/install.sh` is MacBookPro15,1/Omarchy-specific; disables external displays.
- AirPods: `./user/librepods/install.sh`.
- Set battery profile to `power-saver` (`omarchy powerprofiles set battery power-saver`).

## After a `linux-t2` update

```bash
sudo ./kernel/thunderbolt-rtd3/rebuild-module.sh
./kernel/i915-psr/build-modules.sh
sudo ./kernel/i915-psr/install-modules.sh
# reboot
./verify-battery-setup.sh
```

New upstream version: refresh `kernel/i915-psr/base/linux-<new>/` (see its README);
Thunderbolt script downloads the matching source and stops safely if rebase is needed.
`linux-t2-tb-check.timer` warns if overrides are missing/pending reboot.

## Revert

- `sudo ./dgpu-off/revert.sh && sudo reboot`
- `sudo ./kernel/i915-psr/revert-i915.sh && sudo reboot`
- `sudo rm /usr/lib/modules/$(uname -r)/updates/thunderbolt.ko.zst && sudo depmod -a "$(uname -r)" && sudo limine-mkinitcpio linux-t2 && sudo reboot`
- `sudo ./cpu-cap/revert.sh`
- `systemctl --user disable --now t2-battery-tune t2-idle-dim` + remove scripts/units
- `sudo rm /etc/udev/rules.d/99-t2-battery-limit.rules`
- Firefox: remove `~/.config/mozilla/firefox/*/user.js` (backups are `.bak.*`)
