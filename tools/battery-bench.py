#!/usr/bin/env python3
"""Controlled on-battery power measurement for MacBookPro15,1 (no root needed).

Run it while UNLOCKED, at your normal brightness, on battery (AC unplugged):
- idle-anchor: leave apps quiet, screen on, for 60-120 s
- mixed-after: do your normal agent + Firefox + Obsidian + music workflow for
  120-300 s

It samples macsmc rails (PPBR discharge W, PSTR system W, rails) every second,
plus UPower EnergyRate/Energy, battery %, PPD profile, CPU cap and brightness,
then prints/writes median/mean draw and projected runtime at the 80% cap.

    ./tools/battery-bench.py 120 mixed-after
    ./tools/battery-bench.py 60 idle-after

Writes tools/battery-bench-results/<label>-<timestamp>.json.
Refuses to run on AC unless --allow-ac is passed (dry run only).
"""
import argparse
import datetime
import glob
import json
import os
import statistics
import subprocess
import time

UPOWER = "/org/freedesktop/UPower/devices/battery_macsmc_battery"
UPOWER_IFACE = "org.freedesktop.UPower.Device"


def read_int(path):
    try:
        with open(path) as f:
            return int(f.read().strip())
    except (OSError, ValueError):
        return None


def read_text(path):
    try:
        with open(path) as f:
            return f.read().strip()
    except OSError:
        return None


def hwmon_by_name(name):
    for d in glob.glob("/sys/class/hwmon/hwmon*"):
        if read_text(d + "/name") == name:
            return d
    return None


def rail_map(h):
    out = {}
    if not h:
        return out
    for f in glob.glob(os.path.join(h, "power*_label")):
        label = read_text(f)
        if not label:
            continue
        short = label.split("(")[-1].rstrip(")") if "(" in label else label
        out[short] = f.replace("_label", "_input")
    return out


def upower_prop(name):
    try:
        out = subprocess.check_output(
            ["busctl", "--system", "get-property", "org.freedesktop.UPower",
             UPOWER, UPOWER_IFACE, name],
            text=True, stderr=subprocess.DEVNULL, timeout=2).strip()
        parts = out.split()
        if len(parts) >= 2:
            return float(parts[1])
    except Exception:
        pass
    return None


def on_battery():
    up = None
    try:
        out = subprocess.check_output(
            ["busctl", "--system", "get-property", "org.freedesktop.UPower",
             "/org/freedesktop/UPower", "org.freedesktop.UPower", "OnBattery"],
            text=True, stderr=subprocess.DEVNULL, timeout=2).strip()
        up = out.endswith("true")
    except Exception:
        pass
    ac = read_int("/sys/class/power_supply/macsmc-ac/online")
    return bool(up) or ac == 0


def brightness_pct():
    for d in glob.glob("/sys/class/backlight/*"):
        b = read_int(d + "/brightness")
        m = read_int(d + "/max_brightness")
        if b is not None and m:
            return round(100.0 * b / m, 1)
    return None


def screen_on():
    try:
        out = subprocess.check_output(["hyprctl", "monitors", "-j"], text=True,
                                      stderr=subprocess.DEVNULL, timeout=2)
        mons = json.loads(out)
        return all(m.get("dpmsStatus", 0) for m in mons) if mons else None
    except Exception:
        return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("seconds", nargs="?", type=int, default=120)
    ap.add_argument("label", nargs="?", default="run")
    ap.add_argument("--allow-ac", action="store_true", help="dry run only; not a battery result")
    args = ap.parse_args()

    if not on_battery() and not args.allow_ac:
        print("ERROR: AC is online / battery is charging; unplug AC and run again "
              "(use --allow-ac only for a dry run).", file=os.sys.stderr)
        return 2

    h = hwmon_by_name("macsmc_hwmon")
    rails = rail_map(h)
    want = ["PPBR", "PSTR", "POLR", "PORR", "PG0R", "PHPC", "PZ1G", "PCPT",
            "PCPC", "PC0R", "PM0C", "PSLC"]
    vals = {k: [] for k in want}
    up_rates, energies, freqs = [], [], []
    cap_start = read_int("/sys/class/power_supply/macsmc-battery/capacity")
    energy_start = upower_prop("Energy")
    start = datetime.datetime.now().astimezone()
    t0 = time.monotonic()
    n = 0
    while time.monotonic() - t0 < args.seconds:
        for k in want:
            if k in rails:
                v = read_int(rails[k])
                if v is not None:
                    vals[k].append(v / 1e6)
        ur = upower_prop("EnergyRate")
        if ur is not None:
            up_rates.append(ur)
        en = upower_prop("Energy")
        if en is not None:
            energies.append(en)
        f = [read_int(x) for x in glob.glob("/sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq")]
        f = [x for x in f if x]
        if f:
            freqs.append(sum(f) / len(f) / 1000.0)
        n += 1
        time.sleep(1.0)
    elapsed = time.monotonic() - t0

    cap = read_int("/sys/class/power_supply/macsmc-battery/capacity")
    energy_end = upower_prop("Energy")
    efull = (read_int("/sys/class/power_supply/macsmc-battery/energy_full") or 0) / 1e6
    limit = read_int("/sys/class/power_supply/macsmc-battery/charge_control_end_threshold") or 80
    usable_wh = efull * limit / 100.0
    ppbr = statistics.median(vals["PPBR"]) if vals["PPBR"] else None
    pstr = statistics.median(vals["PSTR"]) if vals["PSTR"] else None
    up_med = statistics.median(up_rates) if up_rates else None
    # Prefer PPBR (battery discharge W) for runtime; fall back to UPower rate.
    ppbr_mean = statistics.mean(vals["PPBR"]) if vals["PPBR"] else None
    ppbr_med = ppbr
    avg_w = ppbr_mean if ppbr_mean else up_med
    projected = (usable_wh / avg_w) if avg_w and avg_w > 0 else None
    projected_med = (usable_wh / ppbr_med) if ppbr_med and ppbr_med > 0 else None
    actual_energy_used = None
    if len(energies) >= 2:
        # only meaningful on battery; Energy decreases while discharging
        de = energies[0] - energies[-1]
        if de > -0.05:
            actual_energy_used = (de * 3600.0 / elapsed) if elapsed > 0 else None

    res = {
        "date": start.isoformat(timespec="seconds"),
        "label": args.label,
        "seconds": round(elapsed, 1),
        "battery": bool(on_battery()),
        "ac_online": read_int("/sys/class/power_supply/macsmc-ac/online"),
        "capacity_pct_start": cap_start,
        "capacity_pct_end": cap,
        "capacity_delta_pct": (cap_start - cap) if (cap_start is not None and cap is not None) else None,
        "upower_energy_start_end_wh": [round(energy_start, 3) if energy_start else None, round(energy_end, 3) if energy_end else None],
        "status": read_text("/sys/class/power_supply/macsmc-battery/status"),
        "profile": read_text("/sys/class/power_supply/../../../dev/null") if False else None,
        "cpu_max_khz": read_int("/sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq"),
        "epp": read_text("/sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference"),
        "brightness_pct": brightness_pct(),
        "screen_on": screen_on(),
        "locked": None,
        "energy_full_wh": efull,
        "charge_limit_pct": limit,
        "usable_wh_at_limit": round(usable_wh, 2),
        "samples": n,
        "medians_w": {k: round(statistics.median(v), 3) for k, v in vals.items() if v},
        "means_w": {k: round(statistics.mean(v), 3) for k, v in vals.items() if v},
        "upower_energy_rate_median_w": round(up_med, 3) if up_med else None,
        "upower_energy_wh": round(energies[-1], 3) if energies else None,
        "energy_delta_rate_w": round(actual_energy_used, 3) if actual_energy_used else None,
        "cpu_mhz_median": round(statistics.median(freqs), 0) if freqs else None,
        "ppbr_mean_w": round(ppbr_mean, 3) if ppbr_mean else None,
        "avg_draw_w_used": round(avg_w, 3) if avg_w else None,
        "projected_hours_at_limit_mean": round(projected, 2) if projected else None,
        "projected_hours_at_limit_median": round(projected_med, 2) if projected_med else None,
    }
    try:
        prof = subprocess.check_output(["powerprofilesctl", "get"], text=True, timeout=2).strip()
        res["profile"] = prof
    except Exception:
        pass
    try:
        res["locked"] = subprocess.check_output(["omarchy-shell", "lock", "isLocked"],
                                                text=True, stderr=subprocess.DEVNULL,
                                                timeout=2).strip() == "true"
    except Exception:
        pass
    outdir = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                          "battery-bench-results")
    os.makedirs(outdir, exist_ok=True)
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    path = os.path.join(outdir, f"{args.label}-{stamp}.json")
    with open(path, "w") as fh:
        json.dump(res, fh, indent=2)
    print(json.dumps({k: v for k, v in res.items() if k not in ("medians_w", "means_w")}, indent=2))
    print("medians_w:", json.dumps(res["medians_w"]))
    if not res["battery"]:
        print("NOTE: AC run (--allow-ac dry run); not a battery runtime result.")
    print("saved:", path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
