"""Collect stage results and retain full-rate windows around incident onsets."""
import argparse
import csv
import json
from pathlib import Path

INCIDENTS = {1: "all_grounded_wheels_off_road", 2: "chassis_contact", 4: "rollover", 8: "airborne"}


def collect_incidents(directory, run):
    trace = directory / f'{run["test"]}.csv'
    with trace.open(newline="") as file:
        reader = csv.DictReader(file)
        columns = reader.fieldnames
        rows = list(reader)
    if not rows or columns is None:
        raise ValueError(f"No telemetry in {trace}")
    starts = [(i, int(row["event"])) for i, row in enumerate(rows) if int(row["event"])]
    for sequence, (index, mask) in enumerate(starts, 1):
        if mask == 8:
            continue
        at = float(rows[index]["time_s"])
        nearby = [row for row in rows if at - 2.0 <= float(row["time_s"]) <= at + 1.0]
        name = "_".join(label for bit, label in INCIDENTS.items() if bit & mask)
        output = directory / "incidents"
        output.mkdir(exist_ok=True)
        with (output / f'{run["test"]}_{sequence:02d}_{name}.csv').open("w", newline="") as file:
            writer = csv.DictWriter(file, columns)
            writer.writeheader()
            writer.writerows(nearby)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", type=Path)
    directory = parser.parse_args().directory
    runs = [json.loads(path.read_text()) for path in sorted(directory.glob("*.json"))]
    columns = ["test", "result", "time_s", "progress_m", "route_m", "top_kmh", "full_throttle_s",
               "peak_roll_deg", "peak_vertical_m_s2", "air_s", "offroad_s", "chassis_contact_s",
               "replay_max_position_error_m"]
    with (directory / "summary.csv").open("w", newline="") as file:
        writer = csv.DictWriter(file, columns, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(runs)
    for run in runs:
        collect_incidents(directory, run)


if __name__ == "__main__":
    main()
