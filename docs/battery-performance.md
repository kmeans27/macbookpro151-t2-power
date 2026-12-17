# Battery performance

MacBookPro15,1 (2018 15" MacBook Pro, i7-8750H, 16 GB, Radeon 555X/560X),
Omarchy 4.6.1, stock `linux-t2` 7.3.6-arch1-5-t2, Hyprland 0.57.2.
Battery ~84 % health, 518 cycles. All numbers below are on battery.

## Result

| Metric | Before tweaks | After tweaks |
|---|---|---|
| Active screen-on sessions | 13.8–16.9 W | 11.3–12.3 W median (12.0–14.3 W mean) |
| Screen-on idle (21 % brightness) | 13.48 W | 8.88 W |
| Estimated runtime at 80 % cap | 3.3–4.0 h active | 4.4–4.8 h median (3.8–4.5 h mean) |
| Estimated runtime at 90 % cap | — | 5.0–5.4 h median (4.3–5.1 h mean) |
| Screen-off awake idle | — | 1–1.6 W |
| S3 suspend | — | 0.39 W (0.53 %/h), ~1 s resume |

Final on-battery runs (60–90 s, `tools/battery-bench.py`, 21 % brightness,
`power-saver`, 1.6 GHz cap):

- **Light desktop + agent**: 11.32 W median / 12.00 W mean (PPBR), 11.33 W
  UPower, 54.41 Wh usable at 80 % → 4.81 h median / 4.54 h mean.
- **Mixed Firefox + Strata + agent**: 12.34 W median / 14.27 W mean, 54.53 Wh
  usable at 80 % → 4.42 h median / 3.82 h mean.
- **Overnight suspend** (12 h 42 min, lid closed): 85.19 % → 78.45 %
  (−6.74 % ≈ 4.98 Wh) → **0.39 W**, no unexpected wakes.
  An earlier 14 h suspend before the last round of fixes drew 0.88 %/h (~0.65 W).

## Idle progression

| Change | Median draw |
|---|---|
| Fresh session, no fixes | 13.48 W |
| + Wi-Fi powersave | 12.29 W |
| + Thunderbolt RTD3 override (dGPU already off) | 9.72 W |
| + PSR, gmux brightness fix, CPU cap | 8.88 W |

dGPU off is the biggest single win (~9.5 W saved; PG0R drops to ~0.05 W).
Thunderbolt RTD3 cuts idle rails from ~6.2 W to ~2.7 W (POLR ~1.7 + PORR ~1.0).
PSR + brightness restore saves ~0.8 W. Wi-Fi powersave saves ~1.2 W (latency
trade-off: occasional 20–300 ms spikes on idle links).

## Component measurements

| Fix | Measured effect |
|---|---|
| dGPU off (ACPI `PWRD(1)` + gmux + PCI remove) | ~9.5 W saved; dGPU absent from PCI |
| Thunderbolt RTD3 module override | both controllers D3cold idle; ~2 W rails saved |
| i915 PSR + TCON + flush-exit + gmux brightness | PSR1 active; ~0.8 W idle; brightness stays put |
| Wi-Fi powersave (`wifi.powersave=3`) | −1.2 W idle |
| CPU cap 1.6 GHz in `power-saver` | 5 % less energy/task, 11 % lower all-core throughput (1.6 vs 1.8 GHz) |
| Charge limit 90 % | ~61 Wh usable vs ~54.5 Wh at 80 % (+~6.6 Wh, ~35 min) |
| AirPods `librepods` 10 s BLE scan | ~1.1 W saved when AirPods are disconnected |
| Firefox autoplay/reduced-motion `user.js` | removed hidden muted-video loop at 25–33 % of one core |
| OpenCode `animations:false` (power-saver only) | 1.97 % vs 10.33 % steady core (~5.2× less redraw CPU) |
| Hyprland animations off (power-saver only) | lower compositor wakeups while on battery |
| Screensaver off + idle dim/blank | 13.29 W vs 8.9 W idle during the 180–300 s idle window |
| Obsidian GPU/Wayland flags | CPU load 68.0 % vs 76.5 % at load; interactive 117.9 % vs 121.9 % |
| CPU cap 1.6 vs 1.5 GHz benchmark | 1.334 vs 1.252 GB/s; 10.65 vs 10.31 J/GB core — 1.6 GHz is the compromise |

## Tested, not adopted

| Change | Result |
|---|---|
| Bluetooth off | −0.18 W; not worth losing Bluetooth |
| `no_turbo=1` | −0.09 W idle; cap script covers this better |
| `hwp_dynamic_boost=0`, `teo` cpuidle | 0 W |
| Disabling C1/C1E to force C6 | **+9.6 W** (harmful) |
| Forced PCIe ASPM | write EPERM; manual TB L1 ~0.4 W rails, stability risk |
| KAIT2EN wireless/BT module series (27 patches) | −0.20 W median; reverted, merged fixes expected in 7.4 |
| Old custom `linux-t2-tb` kernel | resume crash; removed |
| `apple_gmux.dgpu_off=1` patch | one boot hang; rejected |
| `vgaswitcheroo OFF` | breaks suspend, caps CPU at PC3 |
| Backlight 0 | −1.38 W; panel is not the idle problem — brightness is the lever |

## Measurement notes

- Use the `macsmc_hwmon` rails: `PG0R` dGPU, `POLR`/`PORR` Thunderbolt/I/O,
  `PSTR` system, `PPBR` battery discharge; compare 60 s medians at fixed brightness.
- An active agent TUI/tool call adds ~4.5 W of redraw/processing. Measure idle
  from a background job with the UI quiet.
- `lspci` and `hyprctl systeminfo` wake Thunderbolt from D3cold for ~20 s; avoid
  during measurements. `tools/power-audit.py` and `tools/battery-bench.py` are
  read-only helpers. `tools/battery-bench-results/` holds the two valid final runs.
