#!/usr/bin/env bash
# Build the KAIT2EN i915 patches for the installed stock linux-t2 kernel.
# No root required: this writes only to ./work and ./dist.
#
# Patches:
#   0001 drm/dp: allow PSR on Apple eDP panels
#   0002 drm/i915/psr: Apple TCON PSR handshake (i915.t2_apple_psr=0 disables)
#   0003 drm/i915/psr: full PSR exit on frontbuffer flush (boot/Plymouth/LUKS fix)
#   0004 drm/i915/backlight: restore gmux brightness after panel power-off
#
# The build uses a clean snapshot of the T2-patched 7.3.6 i915 source so the
# module keeps the stock linux-t2 T2 quirks (DDI A 4-lane quirk, eDP wake,
# fbdev fix). It is compiled against the installed linux-t2-headers, so the
# vermagic and symbol versions match the running kernel.
set -euo pipefail

DIR=$(cd -- "$(dirname -- "$0")" && pwd -P)
PATCHDIR="$DIR/patches"
PKG=linux-t2

PKGVER_FULL=$(pacman -Q "$PKG" | awk '{print $2}')
VER=${PKGVER_FULL#*:}              # 7.3.6.arch1-5
UPSTREAM=${VER%%.arch*}            # 7.3.6

# Do not close the pipe early: works with pipefail and avoids SIGPIPE.
KREL_LIST=$(pacman -Ql "$PKG" | awk -F/ '/\/kernel\/drivers\/gpu\/drm\/i915\/i915\.ko\.zst$/ {print $5}')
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
if [[ ! -f "$BUILD/Makefile" || ! -f "$BUILD/.config" ]]; then
  echo "No kernel build tree at $BUILD; is ${PKG}-headers installed?" >&2
  exit 1
fi
if ! grep -q '^CONFIG_DRM_I915=m$' "$BUILD/.config"; then
  echo "$BUILD/.config does not build i915 as a module (CONFIG_DRM_I915=m required)" >&2
  exit 1
fi

BASE="$DIR/base/linux-$UPSTREAM"
if [[ ! -d "$BASE/drivers/gpu/drm/i915" ]]; then
  echo "No base source snapshot for Linux $UPSTREAM in $BASE" >&2
  echo "After a linux-t2 update to a new upstream version, refresh the snapshot" >&2
  echo "from the matching T2-patched source (see README.md), then re-run this script." >&2
  exit 1
fi

for tool in git make patch gcc zstd modinfo strip; do
  command -v "$tool" >/dev/null || { echo "Missing build tool: $tool" >&2; exit 1; }
done

WORK="$DIR/work/linux-$UPSTREAM"
rm -rf "$WORK"
mkdir -p "$(dirname -- "$WORK")"
cp -a "$BASE" "$WORK"

echo "Applying KAIT2EN i915 patches to Linux $UPSTREAM source..."
while IFS= read -r patch_name; do
  [[ -z "$patch_name" || "$patch_name" == \#* ]] && continue
  patch_file="$PATCHDIR/$patch_name"
  [[ -f "$patch_file" ]] || { echo "Missing patch: $patch_file" >&2; exit 1; }
  if (cd "$WORK" && git apply --reverse --check "$patch_file") >/dev/null 2>&1; then
    echo "  already applied: $patch_name"
    continue
  fi
  if ! (cd "$WORK" && git apply --check "$patch_file") >/dev/null 2>&1; then
    echo "PATCH FAILED: $patch_name (the patch needs a rebase for this source)" >&2
    echo "No modules were changed; stock i915 remains active." >&2
    exit 1
  fi
  (cd "$WORK" && git apply "$patch_file")
  echo "  applied: $patch_name"
done < "$PATCHDIR/series"

# External module builds need trace headers to include themselves relatively.
rewrite_trace_path() {
  local header=$1 upstream=$2 local_path=$3
  if grep -q "^#define TRACE_INCLUDE_PATH $upstream\$" "$header"; then
    sed -i "s|^#define TRACE_INCLUDE_PATH $upstream\$|#define TRACE_INCLUDE_PATH $local_path|" "$header"
  elif ! grep -q "^#define TRACE_INCLUDE_PATH $local_path\$" "$header"; then
    echo "Unexpected TRACE_INCLUDE_PATH in $header" >&2
    exit 1
  fi
}
I915_DIR="$WORK/drivers/gpu/drm/i915"
DISPLAY_DIR="$WORK/drivers/gpu/drm/display"
rewrite_trace_path "$I915_DIR/i915_trace.h" ../../drivers/gpu/drm/i915 .
rewrite_trace_path "$I915_DIR/intel_uncore_trace.h" ../../drivers/gpu/drm/i915 .
rewrite_trace_path "$I915_DIR/display/intel_display_trace.h" ../../drivers/gpu/drm/i915/display display
rewrite_trace_path "$I915_DIR/gvt/trace.h" ../../drivers/gpu/drm/i915/gvt gvt

kunit_line='obj-$(CONFIG_DRM_I915_KUNIT_TEST) += display/tests/'
if grep -qxF "$kunit_line" "$I915_DIR/Makefile"; then
  sed -i 's|^obj-\$(CONFIG_DRM_I915_KUNIT_TEST) += display/tests/$|obj-n += display/tests/|' "$I915_DIR/Makefile"
fi

LOG="$DIR/work/build.log"
: > "$LOG"
echo "Building drm_display_helper for $KREL (log: $LOG)..."
if ! make -j"$(nproc)" -C "$BUILD" M="$DISPLAY_DIR" modules >>"$LOG" 2>&1; then
  echo "drm_display_helper build failed; last lines:" >&2
  tail -60 "$LOG" >&2
  exit 1
fi
echo "Building i915 for $KREL (log: $LOG)..."
if ! make -j"$(nproc)" -C "$BUILD" M="$I915_DIR" modules >>"$LOG" 2>&1; then
  echo "i915 build failed; last lines:" >&2
  tail -60 "$LOG" >&2
  exit 1
fi

DIST="$DIR/dist"
rm -rf "$DIST"
mkdir -p "$DIST"

for entry in \
  "$DISPLAY_DIR/drm_display_helper.ko:drm_display_helper.ko.zst" \
  "$I915_DIR/i915.ko:i915.ko.zst"; do
  src=${entry%%:*}
  out="$DIST/${entry##*:}"
  [[ -f "$src" ]] || { echo "Missing built module: $src" >&2; exit 1; }
  got_vermagic=$(modinfo -F vermagic "$src" | awk '{print $1}')
  if [[ "$got_vermagic" != "$KREL" ]]; then
    echo "vermagic mismatch for $src: got '$got_vermagic', need '$KREL'" >&2
    exit 1
  fi
  strip --strip-debug "$src" || true
  zstd -T0 -q -f -o "$out" "$src"
  echo "Built $out"
done

modinfo "$DIST/i915.ko.zst" > "$DIR/work/i915.modinfo"
if ! grep -q '^parm:.*t2_apple_psr' "$DIR/work/i915.modinfo"; then
  echo "Sanity check failed: t2_apple_psr module parameter missing from i915" >&2
  exit 1
fi

{
  echo "built: $(date -Is)"
  echo "linux-t2: $PKGVER_FULL"
  echo "kernel release: $KREL"
  echo "base snapshot: Linux $UPSTREAM T2-patched source"
  echo "host: $(uname -r)"
  sha256sum "$DIST"/*.ko.zst "$PATCHDIR"/*.patch
} > "$DIST/build-info.txt"

echo
echo "Built modules in $DIST:"
ls -lh "$DIST"
echo "Next: sudo $DIR/install-modules.sh && reboot"
