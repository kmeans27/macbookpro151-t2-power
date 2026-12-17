#!/usr/bin/env bash
# Install the dGPU-off setup for a MacBookPro15,1 (T2, Polaris dGPU) on Omarchy.
#
#   ./install.sh --check     read-only preflight (no root needed)
#   sudo ./install.sh        apply everything, then reboot
#
# Only touches the GPU side: one mkinitcpio drop-in, one modprobe.d file, one
# Limine cmdline group, the dGPU-off unit + resume hook, and acpi_call/dkms.
set -euo pipefail

HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# sudo and pkexec sanitize PATH; Omarchy's helpers are not in secure_path.
export PATH="/usr/share/omarchy/bin:$PATH"
CHECK_ONLY=0
[[ ${1:-} == --check ]] && CHECK_ONLY=1

say()  { printf '\033[1m%s\033[0m\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die()  { printf 'error: %s\n' "$*" >&2; exit 1; }

preflight() {
	[[ $(cat /sys/class/dmi/id/product_name 2>/dev/null) == MacBookPro15,1 ]] ||
		die "not a MacBookPro15,1 (found: $(cat /sys/class/dmi/id/product_name 2>/dev/null))"
	local pci
	pci=$(lspci -nn)
	[[ $pci == *1002:67ef* ]] || die "Radeon 555X/560X (1002:67ef) not present"
	[[ $pci == *8086:3e9b* ]] || die "Intel UHD 630 (8086:3e9b) not present"
	[[ $(uname -r) == *-t2 ]] || die "not running a linux-t2 kernel"
	[[ $(modinfo -F parm apple_gmux 2>/dev/null) == *force_igd* ]] || die "apple_gmux has no force_igd parameter"
	command -v omarchy-boot-cmdline >/dev/null || die "omarchy-boot-cmdline not found"
	command -v omarchy-boot-rebuild >/dev/null || die "omarchy-boot-rebuild not found"
	command -v limine-entry-tool >/dev/null || die "limine-entry-tool not found"
	command -v setpci >/dev/null || die "setpci not found (install pciutils)"
}

if (( ! CHECK_ONLY )); then
	(( EUID == 0 )) || die "run as root: sudo $HERE/install.sh"
fi

preflight
say "preflight OK: MacBookPro15,1, linux-t2 $(uname -r), force_igd available, Limine + Omarchy tooling present"
if (( CHECK_ONLY )); then
	say "check only: nothing was changed"
	exit 0
fi

say "1/6 acpi_call + dkms (only used to call Apple's ACPI PEG0/gmux methods)"
pacman -S --needed --noconfirm dkms acpi_call-dkms
modprobe acpi_call
[[ -e /proc/acpi/call ]] || die "acpi_call did not load; stopping before any change was made"
if ! grep -qa 'PWRD' /sys/firmware/acpi/tables/DSDT /sys/firmware/acpi/tables/SSDT* 2>/dev/null; then
	warn "PWRD was not found in the ACPI tables; the dGPU may power off but stay at PC3"
fi

say "2/6 early GPU ordering (apple_gmux first, then i915, no probe race)"
install -d /etc/mkinitcpio.conf.d /etc/modprobe.d
printf 'MODULES+=(apple_gmux i915)\n' > /etc/mkinitcpio.conf.d/00-t2-dgpu.conf
printf 'softdep i915 pre: apple_gmux\n' > /etc/modprobe.d/t2-gpu-order.conf

say "3/6 kernel cmdline: panel on the Intel iGPU, AMD dGPU never bound"
omarchy-boot-cmdline set t2-dgpu \
	apple_gmux.force_igd=1 fbcon=map:1 i915.enable_guc=2 \
	module_blacklist=amdgpu,snd_hda_intel

say "4/6 dGPU power-off unit + resume hook"
install -m 0755 "$HERE/dgpu-off" /usr/local/bin/dgpu-off
install -m 0644 "$HERE/dgpu-off.service" /etc/systemd/system/dgpu-off.service
install -m 0755 "$HERE/dgpu-off.sleep" /usr/lib/systemd/system-sleep/dgpu-off
systemctl daemon-reload
systemctl enable dgpu-off.service

say "5/6 rebuilding the boot image (this takes a minute or two)"
omarchy-boot-rebuild

say "6/6 done"
cat <<EOF

Reboot now. On the next boot the panel moves to the Intel GPU and the Radeon is
powered off and removed from the PCI bus.

  verify after reboot:  $HERE/verify.sh
  undo everything:      sudo $HERE/revert.sh && sudo reboot

If it ever comes up with a black screen, boot an Omarchy USB and run
sudo $HERE/revert.sh from a chroot.
EOF
