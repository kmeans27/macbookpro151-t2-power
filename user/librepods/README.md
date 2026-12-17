# librepods: stop continuous BLE scanning

Omarchy's AirPods plugin daemon (`io.github.thisisgm.omapods`, binary
`librepods`) scans BLE continuously when AirPods are disconnected. On this
machine that kept the Broadcom combo radio busy (~1.1 W while disconnected).
The patch bounds discovery to 10 s after boot, wake or disconnect.

Source: <https://github.com/thisisgm/omarchy-pods> (or the installed Omarchy
plugin clone at `~/.config/omarchy/plugins/io.github.thisisgm.omapods`).

Quick install: `./install.sh` (or `PLUGIN=/path/to/omarchy-pods ./install.sh`).
It applies the patch, builds with CMake/Ninja, installs `~/.local/bin/librepods`
and restarts `librepods.service`. Manual steps:

From this directory (`user/librepods/`):

```bash
PLUGIN=~/.config/omarchy/plugins/io.github.thisisgm.omapods
git -C "$PLUGIN" apply "$PWD/librepods-ble-scan.patch"
cmake -S "$PLUGIN/daemon" -B "$PLUGIN/daemon/build" -DCMAKE_BUILD_TYPE=Release
cmake --build "$PLUGIN/daemon/build" --target librepods -j"$(nproc)"
install -m0755 "$PLUGIN/daemon/build/librepods" ~/.local/bin/librepods

# If the plugin does not already provide a service, install the unit:
install -Dm0644 librepods.service ~/.config/systemd/user/librepods.service
systemctl --user daemon-reload
systemctl --user restart librepods.service
```

Check: `bluetoothctl show | grep Discovering` should turn from `yes` to `no`
within ~10 s when AirPods are disconnected. `T2_LIBREPODS_SCAN_MS=0` restores
the old continuous scan without rebuilding.

Revert: `git -C "$PLUGIN" checkout -- daemon/ble/blemanager.cpp daemon/ble/blemanager.h`,
rebuild and copy `librepods` back to `~/.local/bin/`, then restart the service.
