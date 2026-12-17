#!/usr/bin/env bash
# Install user-space power tweaks (scripts, systemd user units, Firefox/Obsidian configs).
# Run as the desktop user (no sudo). Needs Omarchy/Hyprland for the profile-aware bits.
set -euo pipefail
DIR=$(cd -- "$(dirname -- "$0")" && pwd -P)

if [[ ${EUID:-$(id -u)} -eq 0 ]]; then
  echo "Run as your normal desktop user, not root" >&2
  exit 1
fi

for cmd in systemctl jq hyprctl powerprofilesctl brightnessctl swayidle; do
  command -v "$cmd" >/dev/null || echo "warning: missing '$cmd' (needed for some tweaks; install it first)" >&2
done

install -d "$HOME/.local/bin" "$HOME/.config/systemd/user"
install -m0755 "$DIR"/bin/* "$HOME/.local/bin/"
install -m0644 "$DIR"/systemd/*.service "$DIR"/systemd/*.timer "$HOME/.config/systemd/user/"

systemctl --user daemon-reload
systemctl --user enable --now \
  t2-battery-tune.service \
  t2-idle-dim.service \
  linux-t2-tb-check.timer \
  linux-t2-tb-watch.timer

# Firefox profile user.js (all default* profiles found).
found_ff=0
while IFS= read -r profile; do
  found_ff=1
  if [[ -f "$profile/user.js" ]] && ! cmp -s "$DIR/config/firefox-user.js" "$profile/user.js"; then
    cp "$profile/user.js" "$profile/user.js.bak.$(date +%s)"
  fi
  install -m0644 "$DIR/config/firefox-user.js" "$profile/user.js"
  echo "Installed Firefox user.js in $profile (restart Firefox)"
done < <(find "$HOME/.config/mozilla/firefox" -maxdepth 1 -mindepth 1 -type d -name '*.default*' 2>/dev/null || true)
if [[ $found_ff -eq 0 ]]; then
  echo "Note: no Firefox profile found; copy config/firefox-user.js into <profile>/user.js if you use Firefox."
fi

# Obsidian: replace -disable-gpu with Wayland/GPU flags.
if [[ -d "$HOME/.config/obsidian" ]]; then
  if [[ -f "$HOME/.config/obsidian/user-flags.conf" ]] && ! cmp -s "$DIR/config/obsidian-user-flags.conf" "$HOME/.config/obsidian/user-flags.conf"; then
    cp "$HOME/.config/obsidian/user-flags.conf" "$HOME/.config/obsidian/user-flags.conf.bak.$(date +%s)"
  fi
  install -m0644 "$DIR/config/obsidian-user-flags.conf" "$HOME/.config/obsidian/user-flags.conf"
  echo "Installed Obsidian user-flags.conf (restart Obsidian)"
else
  echo "Note: ~/.config/obsidian not found; copy config/obsidian-user-flags.conf when Obsidian is installed."
fi

cat <<'EOF'

Installed user services:
  t2-battery-tune  - Hyprland + OpenCode animations off in power-saver
  t2-idle-dim      - idle dim (3/5 min) + dynamic lock (5/8 min) via swayidle
  linux-t2-tb-*    - daily kernel-override check + dGPU/TB/Wi-Fi watcher

Still manual:
  - Mail/OpenCode: animations is set automatically when ~/.config/opencode/cli.json exists.
  - AirPods/librepods: see user/librepods/README.md.
  - Re-login or restart Hyprland if animations did not toggle immediately.
EOF
