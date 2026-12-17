#!/usr/bin/env python3
"""User-space T2 power audit: rails, CPU, top processes, wake rate.

Runs without root on MacBookPro15,1 (macsmc hwmon + /proc). This is the
practical replacement for powertop on this machine, where powertop needs root
and cannot read package C-states/RAPL anyway. Run from a terminal idle for the
duration (agent TUIs add ~4.5 W of rendering):

    ./power-audit.py 60

Rails are medians in watts; process CPU is % of one core over the whole run.
"""
import argparse
import glob
import os
import statistics
import time


def read_int(path):
    try:
        with open(path) as f:
            return int(f.read().strip())
    except (OSError, ValueError):
        return None


def hwmon_by_name(name):
    for d in glob.glob("/sys/class/hwmon/hwmon*"):
        try:
            if open(os.path.join(d, "name")).read().strip() == name:
                return d
        except OSError:
            pass
    return None


def rail_map(h):
    out = {}
    if not h:
        return out
    for f in glob.glob(os.path.join(h, "power*_label")):
        try:
            label = open(f).read().strip()
            short = label.split("(")[-1].rstrip(")") if "(" in label else label
            out[short] = f.replace("_label", "_input")
        except OSError:
            pass
    return out


def proc_times():
    result = {}
    for p in glob.glob("/proc/[0-9]*/stat"):
        try:
            raw = open(p).read()
            r = raw.rfind(")")
            pid = int(p.split("/")[2])
            comm = raw[raw.find("(") + 1:r]
            fields = raw[r + 2:].split()
            # after comm: state(0) ... utime(11) stime(12) cutime(13) cstime(14)
            result[pid] = (comm, int(fields[11]) + int(fields[12]))
        except (OSError, ValueError, IndexError):
            pass
    return result


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("seconds", nargs="?", type=int, default=60)
    ap.add_argument("--interval", type=float, default=1.0)
    args = ap.parse_args()

    h = hwmon_by_name("macsmc_hwmon")
    rails = rail_map(h)
    batteries = sorted(glob.glob("/sys/class/power_supply/macsmc-battery"))
    battery = batteries[0] if batteries else None
    ac = "/sys/class/power_supply/macsmc-ac/online"

    want = ["PPBR", "PSTR", "POLR", "PORR", "PG0R", "PHPC", "PZ1G", "PCPT",
            "PCPC", "PC0R", "PBLR", "PLDC", "PM0C", "PSLC", "PZ4G"]
    values = {k: [] for k in want}
    freqs = []

    stat0 = open("/proc/stat").readline().split()
    proc0 = proc_times()
    t0 = time.monotonic()
    samples = 0
    while time.monotonic() - t0 < args.seconds:
        for k in want:
            if k in rails:
                v = read_int(rails[k])
                if v is not None:
                    values[k].append(v / 1e6)
        f = [read_int(x) for x in glob.glob("/sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq")]
        f = [x for x in f if x]
        if f:
            freqs.append(sum(f) / len(f) / 1000.0)
        samples += 1
        time.sleep(args.interval)

    elapsed = time.monotonic() - t0
    stat1 = open("/proc/stat").readline().split()
    proc1 = proc_times()
    tot = sum(int(x) for x in stat1[1:]) - sum(int(x) for x in stat0[1:])
    idle = int(stat1[4]) - int(stat0[4])
    busy = 100.0 * (1 - idle / tot) if tot else 0.0

    print(f"=== T2 power audit: {samples} samples over {elapsed:.1f}s ===")
    if battery:
        print("battery:", read_int(battery + "/capacity"), "%",
              "status:", open(battery + "/status").read().strip(),
              "power_now:", (read_int(battery + "/power_now") or 0) / 1e6, "W")
    print("ac_online:", read_int(ac), " cpu_busy_last:", f"{busy:.2f}%")
    if freqs:
        print("cpu_mhz: median %.0f min %.0f max %.0f" %
              (statistics.median(freqs), min(freqs), max(freqs)))
    for k in want:
        if values[k]:
            print("%-5s median %.3f W  min %.3f  max %.3f" %
                  (k, statistics.median(values[k]), min(values[k]), max(values[k])))
    print("\nTop processes (% of one core, whole run):")
    rows = []
    for pid, (comm, t) in proc1.items():
        if pid in proc0:
            dt = t - proc0[pid][1]
            if dt > 0:
                rows.append((dt / elapsed, pid, comm))
    for pct, pid, comm in sorted(rows, reverse=True)[:20]:
        if pct >= 0.1:
            print("%6.1f%% %7d %s" % (pct, pid, comm))


if __name__ == "__main__":
    main()
