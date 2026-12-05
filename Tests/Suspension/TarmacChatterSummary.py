"""Summarize TarmacChatterTest CSV files without third-party packages."""

import argparse
import csv
import math
from pathlib import Path
from statistics import mean

CORNERS = ("FL", "FR", "RL", "RR")
MOTION_LIMIT = -0.02


def summarize(path):
    with path.open(newline="") as source:
        rows = [{key: float(value) for key, value in row.items() if value}
                for row in csv.DictReader(source)]
    tick_rate = int(path.stem.rsplit("_", 1)[1])
    if len(rows) != 3 * tick_rate:
        raise ValueError(f"{path}: expected {3 * tick_rate} samples, got {len(rows)}")

    clipped = []
    missed_work = 0.0
    highest_wheel_speed = 0.0
    peak_contact_impulse = 0.0
    contact_losses = 0
    previous_contact = {}
    for sample in rows:
        for corner in CORNERS:
            prefix = f"{corner}_"
            strut_speed = sample[prefix + "strut_speed_m_s"]
            axial_request = sum(sample[prefix + field] for field in ("spring_N", "damper_N", "bump_stop_N"))
            uses_solver_damping = sample.get(prefix + "solver_damper_limit_N", 0.0) > 0.0
            if (not uses_solver_damping and strut_speed < MOTION_LIMIT and axial_request < 0
                    and sample[prefix + "applied_axial_N"] == 0):
                clipped.append(axial_request)
                missed_work += axial_request * strut_speed / tick_rate
            grounded = sample[prefix + "grounded"]
            contact_losses += int(previous_contact.get(corner, False) and not grounded)
            previous_contact[corner] = grounded
            highest_wheel_speed = max(highest_wheel_speed, abs(sample[prefix + "wheel_vy_m_s"]))
            peak_contact_impulse = max(peak_contact_impulse, sample[prefix + "estimated_normal_impulse_Ns"])

    peak_body_acceleration = max(abs(row["chassis_ay_m_s2"]) for row in rows)
    late_body_rms = math.sqrt(mean(row["chassis_ay_m_s2"] ** 2 for row in rows if row["time_s"] > 2))
    return (f"| {path.stem} | {peak_body_acceleration:.2f} | {late_body_rms:.2f} | "
            f"{highest_wheel_speed:.2f} | {peak_contact_impulse:.1f} | {contact_losses} | "
            f"{len(clipped)} | {min(clipped, default=0):.0f} | {missed_work:.2f} |")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    paths = sorted(args.directory.glob("*.csv"))
    if not paths:
        parser.error(f"No CSV files in {args.directory}")
    print("| Case | Peak body m/s² | Body RMS (2–3 s) m/s² | Peak wheel m/s | Peak contact N·s | "
          "Contact losses | Clipped wheel-ticks | Min requested N | Suppressed work J |")
    print("|---|---:|---:|---:|---:|---:|---:|---:|---:|")
    for path in paths:
        print(summarize(path))


if __name__ == "__main__":
    main()
