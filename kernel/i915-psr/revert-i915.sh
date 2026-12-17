#!/usr/bin/env bash
# Revert the KAIT2EN i915 module overrides and rebuild the UKI.
# Stock linux-t2 i915/drm_display_helper become active again after reboot.
#
#   sudo ./kernel/i915-psr/revert-i915.sh
set -euo pipefail

DIR=$(cd -- "$(dirname -- "$0")" && pwd -P)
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
DEST="/usr/lib/modules/$KREL/updates"

removed=0
for mod in drm_display_helper.ko.zst i915.ko.zst; do
  if [[ -e "$DEST/$mod" ]]; then
    rm -f "$DEST/$mod"
    echo "Removed $DEST/$mod"
    removed=1
  fi
done

if (( removed == 0 )); then
  echo "No i915 overrides found in $DEST"
  exit 0
fi

depmod -a "$KREL"
echo "Rebuilding initramfs/UKI for $PKG..."
limine-mkinitcpio "$PKG" 2>&1 | tail -20
echo "Done. Reboot to return to the stock i915/drm_display_helper modules."
