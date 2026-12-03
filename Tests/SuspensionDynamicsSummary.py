"""Summarize CSV traces written by SuspensionDynamicsTest.gd."""
import argparse
import csv
import math
from pathlib import Path

WHEELS = ("FL", "FR", "RL", "RR")


def summarize(path):
    variant, hz, case = path.stem.rsplit("_", 2)
    with path.open(newline="") as source:
        rows = list(csv.DictReader(source))
    if not rows:
        raise ValueError(f"No rows in {path}")
    names = ("ay", "pitch", "roll")
    for row in rows:
        for name in names:
            if not math.isfinite(float(row[name])):
                raise ValueError(f"Non-finite {name} in {path}")

    def maximum_wheel(field):
        return max(float(row[f"{wheel}_{field}"]) for row in rows for wheel in WHEELS)

    grounded_pairs = [
        (a, b, wheel)
        for a, b in zip(rows, rows[1:])
        for wheel in WHEELS
        if a[f"{wheel}_grounded"] == b[f"{wheel}_grounded"] == "1"
    ]
    recontacts = [
        float(b[f"{wheel}_damper"])
        for a, b in zip(rows, rows[1:])
        for wheel in WHEELS
        if a[f"{wheel}_grounded"] == "0" and b[f"{wheel}_grounded"] == "1"
    ]
    normal_jumps = []
    for a, b, wheel in grounded_pairs:
        dot = sum(float(a[f"{wheel}_normal_{axis}"]) * float(b[f"{wheel}_normal_{axis}"]) for axis in "xyz")
        normal_jumps.append(math.degrees(math.acos(max(-1.0, min(1.0, dot)))))

    out = {
        "variant": variant, "hz": int(hz), "case": case,
        "peak_abs_ay_m_s2": max(abs(float(row["ay"])) for row in rows),
        "peak_wheel_load_N": maximum_wheel("load"),
        "peak_compression_damper_N": maximum_wheel("damper"),
        "peak_recontact_damper_N": max(recontacts, default=0.0),
        "peak_normal_jump_deg": max(normal_jumps, default=0.0),
        "peak_cast_pose_error_m": maximum_wheel("pose_error"),
        "peak_pitch_deg": math.degrees(max(abs(float(row["pitch"])) for row in rows)),
        "peak_roll_deg": math.degrees(max(abs(float(row["roll"])) for row in rows)),
        "chassis_contact_ticks": sum(int(row["chassis_contacts"]) > 0 for row in rows),
        "wheel_loss_events": sum(int(rows[-1][f"{wheel}_loss_count"]) for wheel in WHEELS),
        "total_wheel_air_s": sum(float(rows[-1][f"{wheel}_air_time"]) for wheel in WHEELS),
        "drop_first_rebound_mm": "", "drop_damped_hz": "", "drop_effective_zeta": "",
    }
    if case == "drop50":
        heights = [float(row["y"]) for row in rows]
        first_trough = min(range(len(rows)), key=heights.__getitem__)
        peaks = [
            i for i in range(first_trough + 1, len(rows) - 1)
            if heights[i] > 0.0006 and heights[i - 1] < heights[i] >= heights[i + 1]
        ]
        if peaks:
            out["drop_first_rebound_mm"] = heights[peaks[0]] * 1000.0
        if len(peaks) >= 2:
            a, b = peaks[:2]
            out["drop_damped_hz"] = 1.0 / (float(rows[b]["t"]) - float(rows[a]["t"]))
            decrement = math.log(heights[a] / heights[b])
            out["drop_effective_zeta"] = decrement / math.hypot(2.0 * math.pi, decrement)
    return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("traces", type=Path)
    args = parser.parse_args()
    traces = sorted(args.traces.glob("*_*_*.csv"))
    if not traces:
        parser.error("no suspension traces found")
    rows = [summarize(path) for path in traces]
    with (args.traces / "summary.csv").open("w", newline="") as stream:
        writer = csv.DictWriter(stream, rows[0].keys())
        writer.writeheader()
        writer.writerows(rows)


if __name__ == "__main__":
    main()
