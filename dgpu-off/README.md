# T2 dGPU off — MacBookPro15,1

Applied 2026-12-11. Internal panel runs on Intel iGPU; AMD Radeon dGPU is powered off like macOS and removed from the PCI bus at boot and after every resume.

## Files

- `/etc/mkinitcpio.conf.d/00-t2-dgpu.conf` — `apple_gmux` + `i915` early in initramfs
- `/etc/modprobe.d/t2-gpu-order.conf` — `softdep i915 pre: apple_gmux`
- `/etc/limine-entry-tool.d/t2-dgpu.conf` — `apple_gmux.force_igd=1 fbcon=map:1 i915.enable_guc=2 module_blacklist=amdgpu,snd_hda_intel`
- `/usr/local/bin/dgpu-off` + `/etc/systemd/system/dgpu-off.service` + `/usr/lib/systemd/system-sleep/dgpu-off`
- `dkms` + `acpi_call-dkms` (ACPI calls; must be rebuilt for each kernel)

## How it works

Unbinds simpledrm, removes HDMI audio while card is powered, calls ACPI `PWRD(1)` to park PEG0, cuts gmux power (`MBWR 0x50 ...`), then removes `0000:01:00.0` from PCI. Sleep hook repeats it post-resume. PG0R ≈ 0.07–0.14 W. External USB-C/HDMI displays no longer work while dGPU is off.

## Check / troubleshoot

`./verify.sh`; logs: `journalctl -b -u dgpu-off`. If dGPU comes back after resume, `sudo systemctl restart dgpu-off` (watcher normally alerts within 1 min).

## Revert

`sudo ./revert.sh && sudo reboot`. If boot is black, use Omarchy USB chroot and run `revert.sh`.

Sources: <https://wiki.t2linux.org/guides/hybrid-graphics/>, <https://gist.github.com/axxapy/d0d1773d3adfef4822910bc9521f89cce>, Omarchy #9609.
