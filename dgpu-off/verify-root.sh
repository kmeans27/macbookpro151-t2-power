#!/bin/sh
# Root-only verification that the installed UKI really contains the dGPU-off setup.
set -u
UKI=/boot/EFI/Linux/omarchy_linux-t2.efi
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "== embedded kernel cmdline"
if objcopy -O binary --only-section=.cmdline "$UKI" "$TMP/cmdline" 2>/dev/null; then
	tr '\0' '\n' < "$TMP/cmdline" | tr ' ' '\n' |
		grep -E 'force_igd|fbcon=|enable_guc|module_blacklist' || echo "MISSING"
else
	echo "could not read .cmdline"
fi

echo "== initramfs modules and softdep"
objcopy -O binary --only-section=.initrd "$UKI" "$TMP/initrd" 2>/dev/null
lsinitcpio -n "$TMP/initrd" 2>/dev/null |
	grep -E 'apple-gmux\.ko|i915\.ko|t2-gpu-order\.conf' | head

echo "== early modprobe list (/config MODULES=)"
( cd "$TMP" && lsinitcpio -x initrd >/dev/null 2>&1 )
find "$TMP" -name config -type f -exec grep -H '^MODULES=' {} \; 2>/dev/null | head -1

echo "== limine.conf cmdline for linux-t2"
grep -n -A12 '/linux-t2' /boot/limine.conf 2>/dev/null | grep -E 'linux-t2|cmdline' | head -6
