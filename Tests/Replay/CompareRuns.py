#!/usr/bin/env python3
"""Summarize a recorded drive, or compare it with a replay of it.

    python3 Tests/Replay/CompareRuns.py <drive.csv>              # markers and events
    python3 Tests/Replay/CompareRuns.py <drive.csv> <replay.csv> # divergence over time
"""
import csv
import math
import sys

WHEELS = ("FL", "FR", "RL", "RR")


def load(path):
    with open(path, newline="") as f:
        rows = list(csv.DictReader(f))
    return [{k: float(v) for k, v in row.items()} for row in rows]


def position(row):
    return (row["pos_x"], row["pos_y"], row["pos_z"])


def window(rows, center, before, after):
    return [r for r in rows if center - before <= r["time_s"] <= center + after]


def describe(rows, label):
    near = rows
    peak_vert = max(near, key=lambda r: abs(r["vert_accel_m_s2"]))
    peak_roll = max(near, key=lambda r: abs(r["roll_rad"]))
    airborne = sum(1 for r in near if all(r[f"{w}_Fz_N"] <= 0.0 for w in WHEELS))
    lifted = {w: sum(1 for r in near if r[f"{w}_Fz_N"] <= 0.0) for w in WHEELS}
    hz = 1.0 / (rows[1]["time_s"] - rows[0]["time_s"]) if len(rows) > 1 else 120.0
    print(f"  {label}")
    print(f"    speed {near[0]['speed_m_s'] * 3.6:.0f} -> {near[-1]['speed_m_s'] * 3.6:.0f} km/h,"
          f" gear {int(near[0]['gear'])}")
    print(f"    peak vertical accel {peak_vert['vert_accel_m_s2']:+.1f} m/s² at {peak_vert['time_s']:.2f} s")
    print(f"    peak roll {math.degrees(peak_roll['roll_rad']):+.1f}° at {peak_roll['time_s']:.2f} s")
    print(f"    all wheels airborne {airborne / hz:.2f} s; wheel unloaded s: "
          + ", ".join(f"{w} {n / hz:.2f}" for w, n in lifted.items()))


def summarize(rows):
    duration = rows[-1]["time_s"] - rows[0]["time_s"]
    print(f"{len(rows)} ticks, {duration:.1f} s, top speed {max(r['speed_m_s'] for r in rows) * 3.6:.0f} km/h")
    recoveries = [r["time_s"] for r in rows if r["recover"] > 0.5]
    if recoveries:
        print("recoveries at " + ", ".join(f"{t:.2f} s" for t in recoveries))
    markers = [r for r in rows if r["marker"] > 0.5]
    if not markers:
        print("no markers")
    for m in markers:
        describe(window(rows, m["time_s"], 3.0, 1.0), f"marker {int(m['marker'])} at {m['time_s']:.2f} s (window -3 s .. +1 s)")


def compare(recorded, replayed):
    by_time = {round(r["time_s"], 4): r for r in recorded}
    pairs = [(by_time[round(r["time_s"], 4)], r) for r in replayed if round(r["time_s"], 4) in by_time]
    if not pairs:
        print("no overlapping ticks")
        return
    start = pairs[0][0]["time_s"]
    print(f"{len(pairs)} overlapping ticks from {start:.2f} s")
    print("   t (s)   pos err (m)   speed Δ (km/h)   roll Δ (°)   max wheel Fz Δ (N)")
    checkpoints = [0.0, 0.1, 0.25, 0.5, 1.0, 2.0, 3.0, 5.0, 10.0, 20.0, 60.0]
    for offset in checkpoints:
        candidates = [p for p in pairs if p[0]["time_s"] >= start + offset - 1e-6]
        if not candidates:
            break
        a, b = candidates[0]
        err = math.dist(position(a), position(b))
        fz = max(abs(a[f"{w}_Fz_N"] - b[f"{w}_Fz_N"]) for w in WHEELS)
        print(f"  {a['time_s']:6.2f}   {err:10.4f}   {(b['speed_m_s'] - a['speed_m_s']) * 3.6:+13.2f}"
              f"   {math.degrees(b['roll_rad'] - a['roll_rad']):+10.2f}   {fz:12.0f}")
    worst = max(pairs, key=lambda p: math.dist(position(p[0]), position(p[1])))
    print(f"max position error {math.dist(position(worst[0]), position(worst[1])):.3f} m at {worst[0]['time_s']:.2f} s")


def main():
    if len(sys.argv) == 2:
        summarize(load(sys.argv[1]))
    elif len(sys.argv) == 3:
        compare(load(sys.argv[1]), load(sys.argv[2]))
    else:
        print(__doc__)
        sys.exit(2)


if __name__ == "__main__":
    main()
