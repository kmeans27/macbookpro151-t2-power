# Notes and gotchas

## Kernel module overrides

- Overrides live in `/usr/lib/modules/$(uname -r)/updates/` and are tied to the
  exact kernel release (`vermagic`). After a `linux-t2` update, rebuild both
  Thunderbolt and i915/display overrides and reboot. Until then stock modules
  load: safe, but ~11 W idle, no PSR and no brightness restore.
- `acpi_call` is DKMS; without it for the running kernel, `dgpu-off` cannot park
  PEG0 and the dGPU can stay powered (~9.5 W). `linux-t2-tb-check.timer` checks
  this daily and after boot.
- PSR needs both the TCON handshake and the flush-exit patch, otherwise fbcon,
  Plymouth and the LUKS prompt can be black at boot. If PSR ever glitches, boot
  with `i915.t2_apple_psr=0` (brightness fix stays active).
- `i915.enable_guc=2` taints the kernel but is kept for T2 iGPU/suspend
  stability. Never unload `t2bce_*` before suspend; it handles BCE/VHCI/audio
  resume internally.
- Boot files: `/etc/limine-entry-tool.d/t2-*.conf`; Omarchy's Limine tooling
  rewrites `/boot/limine.conf`, so keep changes in those drop-ins.
- `limine-mkinitcpio linux-t2` rebuilds the UKI after installing module overrides.

## Hardware / system

- S3 deep works (~1 s resume), dGPU is re-parked by the sleep hook, TB returns
  to D3cold. Keyboard/trackpad cannot wake T2 from S3 (hardware limit).
- Thunderbolt: a USB-C device on buses 3–6 legitimately keeps that controller
  powered; `linux-t2-tb-watch` only alerts when no USB device is attached.
- dGPU off disables external HDMI/USB-C displays; the internal panel runs on
  Intel iGPU. If the screen is black, boot the Omarchy USB or add
  `i915.t2_apple_psr=0`; revert with `dgpu-off/revert.sh`.
- NetworkManager `conf.d` is read alphabetically: `zz-wifi-powersave.conf` must
  sort after Omarchy's `omarchy-wifi-powersave.conf`.
- T2 internal NCM Ethernet (`ac:de:48:00:11:22`, rename if yours differs) has no
  DHCP server; udev renames it `t2_ncm` and NetworkManager unmanages it.
- Charge limit overrides Omarchy presets (80/100). `upower -i` prints its default
  80 % hwdb value; read `/sys/class/power_supply/macsmc-battery/charge_control_end_threshold`
  for the real value. `omarchy battery limit on/off/once` can overwrite it until
  the udev add event or next boot.
- Lid close suspends on battery and AC via
  `40-lid-external-power-suspend.conf` (overrides Omarchy's AC-lid ignore).
  `macsmc-ac` remains an enabled wake source; plugging AC with the lid closed
  wakes briefly, then logind rechecks after its 30 s holdoff and re-suspends.
  To avoid even that wake, disable `macsmc-ac/power/wakeup` with a udev rule.
- `t2-cpu-cap.service` must be `WantedBy=graphical.target`; using
  `multi-user.target` creates an ordering cycle with power-profiles-daemon and
  systemd drops the job at boot.
- `t2-battery-tune` uses Hyprland 0.57 Lua config syntax via `hyprctl eval`
  (`hyprctl keyword animations:enabled` returns an error/rc 0 on Lua configs).
  It only changes animations in `power-saver` and restores them otherwise.
  OpenCode picks up `animations:false` at next TUI start.
- `t2-idle-dim` uses `swayidle` for 3 min/5 min dim and sets Omarchy
  `shell.json` lock timeout dynamically (5 min power-saver, 8 min balanced).
  Edit the 180/300/480 s values in `t2-idle-dim` if you want different timeouts.
- The watcher can fire in the same second as resume, before the sleep hook
  re-parks PEG0; it sleeps 2 s and re-reads PG0R before alerting.
- UPower history is available without root over D-Bus `GetHistory`
  (`rate`, `charge`, `voltage`, `time-empty`, `time-full`) on
  `battery_macsmc_battery`.
