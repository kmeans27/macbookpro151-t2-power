#!/usr/bin/env bash
# Install the built KAIT2EN i915 modules as overrides for the installed
# linux-t2 release, update module dependencies, and rebuild the UKI.
#
# Run as root after build-modules.sh, then reboot:
#   sudo ./kernel/i915-psr/install-modules.sh
set -euo pipefail

DIR=$(cd -- "$(dirname -- "$0")" && pwd -P)
DIST="$DIR/dist"
PKG=linux-t2

if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  echo "Must run as root: sudo $0" >&2
  exit 1
fi

KREL_LIST=$(pacman -Ql "$PKG" | awk -F/ '/\/kernel\/drivers\/gpu\/drm\/i915\/i915\.ko\.zst$/ {print $5}')
mapfile -t KRELS < <(printf '%s\n' "$KREL_LIST" | sed '/^$/d' | sort -u)
if (( ${#KRELS[@]} != 1 )); then
  echo "Cannot determine a unique kernel release for $PKG (got: ${KRELS[*]:-none})" >&2
  exit 1
fi
KREL=${KRELS[0]}

for mod in drm_display_helper.ko.zst i915.ko.zst; do
  [[ -f "$DIST/$mod" ]] || {
    echo "Missing $DIST/$mod; run $DIR/build-modules.sh first." >&2
    exit 1
  }
  got_vermagic=$(modinfo -F vermagic "$DIST/$mod" | awk '{print $1}')
  if [[ "$got_vermagic" != "$KREL" ]]; then
    echo "$mod was built for '$got_vermagic', but installed linux-t2 is '$KREL'." >&2
    echo "Re-run $DIR/build-modules.sh, then this script." >&2
    exit 1
  fi
done

DEST="/usr/lib/modules/$KREL/updates"
install -d -m0755 "$DEST"
for mod in drm_display_helper.ko.zst i915.ko.zst; do
  install -m0644 "$DIST/$mod" "$DEST/$mod"
  echo "Installed $DEST/$mod"
done

depmod -a "$KREL"
echo "Rebuilding initramfs/UKI for $PKG..."
limine-mkinitcpio "$PKG" 2>&1 | tail -20

echo
echo "Done. Reboot to load the patched i915 modules."
echo "If PSR causes flicker/black screen, boot with kernel parameter: i915.t2_apple_psr=0"
echo "(that disables PSR only; the brightness fix stays active)."
echo "To remove both module overrides: sudo $DIR/revert-i915.sh && reboot"
