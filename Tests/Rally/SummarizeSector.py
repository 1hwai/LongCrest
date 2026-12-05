"""Summarize coordinate-gated 695–720 m traces from StageValidation.gd."""
import argparse
import csv
import json
from math import sqrt
from pathlib import Path
from statistics import mean, pstdev

WHEELS = ("FL", "FR", "RL", "RR")


def summarize(path):
    with path.open(newline="") as source:
        rows = [row for row in csv.DictReader(source) if row["review_sector"] == "1"]
    if len(rows) < 2:
        raise ValueError(f"{path}: sector was not traversed")
    dt = float(rows[1]["time_s"]) - float(rows[0]["time_s"])
    start = float(rows[0]["time_s"])
    first = {}
    zero_ticks = dict.fromkeys(WHEELS, 0)
    losses = dict.fromkeys(WHEELS, 0)
    prev_zero = set()
    peak_pre5_accel = 0.0
    peak_recontact_load = 0.0
    previous_row = None
    for row in rows:
        roll = abs(float(row["roll_deg"]))
        zero = {wheel for wheel in WHEELS if float(row[f"{wheel}_load_N"]) <= 0}
        time = round(float(row["time_s"]) - start, 4)
        for wheel in zero:
            zero_ticks[wheel] += 1
            losses[wheel] += int(wheel not in prev_zero)
        if previous_row is not None:
            for wheel in prev_zero - zero:
                peak_recontact_load = max(peak_recontact_load, float(row[f"{wheel}_load_N"]))
        prev_zero = zero
        previous_row = row
        for key, active in (
            ("1 wheel zero", bool(zero)), ("2 wheels zero", len(zero) >= 2),
            ("3 wheels zero", len(zero) >= 3), ("roll 3 deg", roll >= 3),
            ("roll 5 deg", roll >= 5), ("chassis contact", row["chassis_contact"] == "1"),
        ):
            if active and key not in first:
                first[key] = {"relative_s": time, "stage_s": float(row["time_s"]),
                              "wheels_zero": sorted(zero)}
                if key == "chassis contact":
                    first[key]["shape"] = row.get("chassis_shape")
                    first[key]["impulse_Ns"] = float(row.get("chassis_impulse_Ns", 0))
        if "roll 5 deg" not in first:
            peak_pre5_accel = max(peak_pre5_accel, abs(float(row["lateral_accel_m_s2"])))
    peak = max(rows, key=lambda row: abs(float(row["roll_deg"])))
    first["peak roll"] = {"relative_s": round(float(peak["time_s"]) - start, 4),
                          "stage_s": float(peak["time_s"])}
    return {
        "test": path.stem,
        "result": json.loads(path.with_suffix(".json").read_text())["result"],
        "entry_speed_m_s": float(rows[0]["speed_m_s"]),
        "vertical_accel_rms_m_s2": sqrt(mean(float(row["ay_m_s2"]) ** 2 for row in rows)),
        "wheel_load_sd_N": [pstdev(float(row[f"{wheel}_load_N"]) for row in rows) for wheel in WHEELS],
        "zero_load_events": losses,
        "zero_load_wheel_seconds": {wheel: round(count * dt, 4) for wheel, count in zero_ticks.items()},
        "max_roll_deg": abs(float(peak["roll_deg"])),
        "peak_first_recontact_load_N": peak_recontact_load,
        "peak_wheel_compression_m": max(float(row[f"{wheel}_compression_m"]) for row in rows for wheel in WHEELS),
        "peak_pre5_lateral_accel_m_s2": peak_pre5_accel,
        "max_tire_usage": max(float(row[f"{wheel}_usage"]) for row in rows for wheel in WHEELS),
        "events": first,
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    print(json.dumps([summarize(path) for path in sorted(args.directory.glob("*.csv"))], indent=2))
