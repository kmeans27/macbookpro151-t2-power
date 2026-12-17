#!/usr/bin/env bash
# Patch the Omarchy AirPods plugin daemon to bound BLE scanning, rebuild, install.
set -euo pipefail
DIR=$(cd -- "$(dirname -- "$0")" && pwd -P)
PLUGIN=${PLUGIN:-$HOME/.config/omarchy/plugins/io.github.thisisgm.omapods}

if [[ ! -d "$PLUGIN/daemon" ]]; then
  echo "AirPods plugin not found at $PLUGIN" >&2
  echo "Install io.github.thisisgm.omapods first, or set PLUGIN=/path/to/omarchy-pods" >&2
  exit 1
fi
for tool in git cmake ninja; do
  command -v "$tool" >/dev/null || { echo "Missing build tool: $tool" >&2; exit 1; }
done

if git -C "$PLUGIN" apply --reverse --check "$DIR/librepods-ble-scan.patch" >/dev/null 2>&1; then
  echo "BLE scan patch already applied"
else
  git -C "$PLUGIN" apply "$DIR/librepods-ble-scan.patch"
  echo "Applied librepods-ble-scan.patch"
fi

cmake -S "$PLUGIN/daemon" -B "$PLUGIN/daemon/build" -G Ninja -DBUILD_TESTING=OFF
cmake --build "$PLUGIN/daemon/build" --target librepods -j"$(nproc)"
install -Dm0755 "$PLUGIN/daemon/build/librepods" "$HOME/.local/bin/librepods"

if [[ ! -e "$HOME/.local/share/systemd/user/librepods.service" ]]; then
  install -Dm0644 "$DIR/librepods.service" "$HOME/.config/systemd/user/librepods.service"
fi
systemctl --user daemon-reload
if systemctl --user list-unit-files librepods.service >/dev/null 2>&1; then
  systemctl --user restart librepods.service || systemctl --user enable --now librepods.service
else
  systemctl --user enable --now librepods.service
fi
echo "Installed patched librepods to ~/.local/bin/librepods and restarted the service."
