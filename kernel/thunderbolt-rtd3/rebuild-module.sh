#!/usr/bin/env bash
# Build the KAIT2EN Titan Ridge runtime-PM thunderbolt module for the
# installed stock linux-t2 kernel and install it as a module override.
#
# Run as root after a linux-t2 update, then reboot:
#   sudo ./kernel/thunderbolt-rtd3/rebuild-module.sh
#
# Safe on failure: if the patch does not apply or the build fails, the stock
# module keeps being used (the Thunderbolt power saving is just inactive).
set -euo pipefail

DIR=$(cd -- "$(dirname -- "$0")" && pwd -P)
PATCH="$DIR/titan-ridge-rtd3.patch"
PKG=linux-t2

if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  echo "Must run as root: sudo $0" >&2
  exit 1
fi

PKGVER_FULL=$(pacman -Q "$PKG" | awk '{print $2}')
VER=${PKGVER_FULL#*:}              # 7.3.6.arch1-5
UPSTREAM=${VER%%.arch*}            # 7.3.6
KREL_LIST=$(pacman -Ql "$PKG" | awk -F/ '/\/kernel\/drivers\/thunderbolt\/thunderbolt\.ko\.zst$/ {print $5}')
mapfile -t KRELS < <(printf '%s\n' "$KREL_LIST" | sed '/^$/d' | sort -u)
if (( ${#KRELS[@]} != 1 )); then
  echo "Cannot determine a unique kernel release for $PKG (got: ${KRELS[*]:-none})" >&2
  exit 1
fi
KREL=${KRELS[0]}

HDR_FULL=$(pacman -Q "${PKG}-headers" 2>/dev/null | awk '{print $2}' || true)
if [[ -z "$HDR_FULL" || "${HDR_FULL#*:}" != "$VER" ]]; then
  echo "Need ${PKG}-headers matching $PKG ($VER); got: ${HDR_FULL:-not installed}" >&2
  echo "Install it with: sudo pacman -S ${PKG}-headers" >&2
  exit 1
fi

BUILD="/usr/lib/modules/$KREL/build"
[[ -f "$BUILD/Makefile" ]] || { echo "No kernel build tree at $BUILD" >&2; exit 1; }
[[ -f "$PATCH" ]] || { echo "Patch missing: $PATCH" >&2; exit 1; }

WORK="$DIR/work"
CACHE="$DIR/cache"
mkdir -p "$WORK" "$CACHE"

TAR="$DIR/../linux-$UPSTREAM.tar.xz"
[[ -f "$TAR" ]] || TAR="$CACHE/linux-$UPSTREAM.tar.xz"
if [[ ! -f "$TAR" ]]; then
  MAJOR=${UPSTREAM%%.*}
  URL="https://cdn.kernel.org/pub/linux/kernel/v${MAJOR}.x/linux-${UPSTREAM}.tar.xz"
  echo "Downloading $URL (only drivers/thunderbolt is used)..."
  curl -fL --retry 3 -o "$TAR.part" "$URL"
  WANT=$(curl -fsSL "https://cdn.kernel.org/pub/linux/kernel/v${MAJOR}.x/sha256sums.asc" |
    awk -v f="linux-${UPSTREAM}.tar.xz" '$2==f {print $1}')
  if [[ -n "${WANT:-}" ]]; then
    GOT=$(sha256sum "$TAR.part" | awk '{print $1}')
    if [[ "$GOT" != "$WANT" ]]; then
      rm -f "$TAR.part"
      echo "sha256 mismatch for linux-${UPSTREAM}.tar.xz" >&2
      exit 1
    fi
  fi
  mv "$TAR.part" "$TAR"
fi

SRC="$WORK/linux-$UPSTREAM"
TB="$SRC/drivers/thunderbolt"
rm -rf "$TB"
mkdir -p "$SRC"
tar -xJf "$TAR" -C "$SRC" --strip-components=1 "linux-${UPSTREAM}/drivers/thunderbolt"

echo "Applying $(basename "$PATCH") to clean $UPSTREAM thunderbolt source..."
if ! (cd "$SRC" && patch -Np1 --fuzz=0 < "$PATCH"); then
  echo "Patch does not apply cleanly to $UPSTREAM; it needs a rebase." >&2
  echo "Stock module remains active (Thunderbolt power saving inactive)." >&2
  exit 1
fi

echo "Building thunderbolt.ko for $KREL..."
make -C "$BUILD" M="$TB" modules -j"$(nproc)"
KO="$TB/thunderbolt.ko"
[[ -f "$KO" ]] || { echo "Build produced no thunderbolt.ko" >&2; exit 1; }
got_vermagic=$(modinfo -F vermagic "$KO" | awk '{print $1}')
if [[ "$got_vermagic" != "$KREL" ]]; then
  echo "Built module vermagic does not match $KREL (got: $got_vermagic)" >&2
  exit 1
fi

DEST_DIR="/usr/lib/modules/$KREL/updates"
install -d -m0755 "$DEST_DIR"
zstd -T0 -q -f -o "$DEST_DIR/thunderbolt.ko.zst" "$KO"
depmod -a "$KREL"
echo "Installed $DEST_DIR/thunderbolt.ko.zst"

echo "Rebuilding initramfs/UKI for $PKG..."
limine-mkinitcpio "$PKG" 2>&1 | tail -20

if [[ "$(uname -r)" = "$KREL" ]]; then
  echo "Done. Reboot to load the patched module from the rebuilt initramfs."
else
  echo "Done. Reboot into $KREL to use the patched module."
fi
