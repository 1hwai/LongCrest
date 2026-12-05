#!/usr/bin/env bash
set -eu

# Run from the LongCrest project directory.
godot_binary=${1:-godot}
output=${2:-/tmp/longcrest-sector}
grip_scale=${3:-1.0}
mkdir -p "$output"

run_case() {
	local hz=$1 surface=$2
	shift 2
	"$godot_binary" --headless --fixed-fps "$hz" --log-file "$output/$hz-$surface.log" \
		--script Tests/Rally/StageValidation.gd -- --pace=survey --sector \
		"--output=$output" "--suffix=_$surface" "--grip-scale=$grip_scale" "$@"
}

run_case 120 rigid --rigid-gravel
run_case 120 elastic --elastic-gravel
run_case 120 damped
run_case 120 fixed --steady-entry
run_case 60 fixed --60 --steady-entry
python3 Tests/Rally/SummarizeSector.py "$output" > "$output/summary.json"
