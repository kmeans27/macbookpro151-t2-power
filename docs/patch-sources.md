# Patch sources and credits

- **Thunderbolt Titan Ridge RTD3**: KAIT2EN
  `patches/runtime/thunderbolt/0001-thunderbolt-add-Titan-Ridge-and-Ice-Lake-RTD3-on-Apple-T2-Macs.patch`
  (Nov 2026), <https://kait2en.org/patches.html>. Included as
  `kernel/thunderbolt-rtd3/titan-ridge-rtd3.patch`.
- **i915 Apple PSR**:
  - `0001-drm-dp-allow-psr-on-apple-panels.patch` — KAIT2EN
  - `0002-drm-i915-psr-apple-tcon-handshake.patch` — KAIT2EN
  - `0003-drm-i915-psr-apple-tcon-flush-exit.patch` — axxapy,
    <https://gist.github.com/axxapy/827a5cc249492fa201feb4b839c56745>
  - `0004-drm-i915-backlight-restore-the-gmux-brightness-on-T2-MacBook-Pros.patch`
    — Andre Eikmeyer / KAIT2EN, context rebased for 7.3.6
- **dGPU power-off**: based on T2 Linux hybrid graphics notes and axxapy's
  `t2-dgpu-off`, <https://gist.github.com/axxapy/d0d1773d3adfef4822910bc9521f89cce>.
- **AirPods BLE scan**: `thisisgm/omarchy-pods` (maintenance-only at v1.3.7;
  active development moved to Superwhisper Pods).

Upstream checked 2026-12-16: KAIT2EN listed 49 patches (15 merged, 18 under
review). The wireless/Bluetooth series including brcmfmac in-band deep sleep
was tested here at −0.20 W median idle and reverted; merged fixes are expected
in Linux 7.4. This repository targets stock `linux-t2` 7.3.6; patches may need
rebasing on newer kernels.
