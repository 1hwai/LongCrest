extends SceneTree
## Replays a recorded drive (F8 telemetry CSV + JSON sidecar) headlessly.
## The replay is written in the same CSV format so both runs can be compared.
##
##   ~/Applications/Godot --headless --path . --script Tests/Replay/ReplayDrive.gd -- \
##       --recording=<drive.csv> [--output=<out.csv>] [--setup=<res://...tres>]
##       [--from=<s>] [--to=<s>] | [--marker=<n> [--pre=<s>] [--post=<s>]]
##
## A window starts from the recorded state at that tick, so any part of a drive
## can be replayed. The replay stops before a recovery (vehicle reset).

const SETTLE_TICKS := 30
const WHEEL_NAMES := ["FL", "FR", "RL", "RR"]
const WHEEL_FIELDS := ["omega_rad_s", "compression_m", "compression_speed_m_s", "Fz_N"]
const STATE_FIELDS := ["time_s", "gear", "engine_rad_s", "pos_x", "pos_y", "pos_z",
	"quat_x", "quat_y", "quat_z", "quat_w", "vel_x", "vel_y", "vel_z",
	"ang_vel_x", "ang_vel_y", "ang_vel_z", "input_steering", "input_throttle", "input_brake",
	"input_clutch", "parking", "parked", "auto_clutch", "shift_remaining_s", "steer_angle_rad",
	"engine_running", "engine_starting", "input_device", "recover", "marker"]

var data := {}
var row_count := 0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var parts := arg.trim_prefix("--").split("=", true, 1)
			args[parts[0]] = parts[1]
	var source: String = args.get("recording", "")
	if source.is_empty():
		_fail("--recording=<drive.csv> is required")
		return
	var meta := _read_meta(source.get_basename() + ".json")
	if meta.is_empty():
		_fail("Missing or invalid sidecar: " + source.get_basename() + ".json")
		return
	var error := _read_rows(source)
	if not error.is_empty():
		_fail(error)
		return
	var hz := int(meta.get("physics_hz", 120))
	Engine.physics_ticks_per_second = hz

	var window := _window(args, hz)
	if window.is_empty():
		_fail("Requested window or marker is not in the recording")
		return
	var first: int = window[0]
	var last: int = window[1]
	for k in range(first + 1, last):
		if data.recover[k] > 0.5:
			last = k
			break

	var packed := load(meta.get("scene", "")) as PackedScene
	if packed == null:
		_fail("Cannot load scene: %s" % meta.get("scene", ""))
		return
	var scene := packed.instantiate()
	var car := scene.get_node_or_null(NodePath(meta.get("vehicle_path", ""))) as DynamicsBody
	if car == null:
		scene.free()
		_fail("Vehicle not found at %s" % meta.get("vehicle_path", ""))
		return
	var setup_path: String = args.get("setup", "")
	if not setup_path.is_empty():
		car.setup = load(setup_path) as VehicleSetup
		if car.setup == null:
			scene.free()
			_fail("Cannot load setup: " + setup_path)
			return
	root.add_child(scene)
	current_scene = scene
	var telemetry: Node = null
	for child in car.get_children():
		if child.has_method("begin_recording"):
			telemetry = child
	if telemetry == null:
		_fail("Vehicle has no telemetry recorder")
		return
	for i in SETTLE_TICKS:
		await physics_frame

	var output: String = args.get("output", source.get_basename() + "_replay.csv")
	var max_error := 0.0
	var max_error_time := 0.0
	var first_cm := -1.0
	var first_meter := -1.0
	for k in range(first, last):
		await physics_frame
		if k == first:
			_restore(car, k)
			var started := telemetry.call("begin_recording", output, {
				"replay_of": source, "start_time_s": data.time_s[k],
				"replay_setup": car.setup.resource_path}) as String
			if started.is_empty():
				_fail("Cannot write " + output)
				return
		var recorded := Vector3(data.pos_x[k], data.pos_y[k], data.pos_z[k])
		var drift := car.global_position.distance_to(recorded)
		if drift > max_error:
			max_error = drift
			max_error_time = data.time_s[k]
		if first_cm < 0.0 and drift > 0.01:
			first_cm = data.time_s[k]
		if first_meter < 0.0 and drift > 1.0:
			first_meter = data.time_s[k]
		_apply_controls(car, k)
	await physics_frame
	telemetry.call("end_recording")
	print(JSON.stringify({
		"output": ProjectSettings.globalize_path(output),
		"from_s": data.time_s[first], "to_s": data.time_s[last - 1],
		"stopped_at_recovery": last < window[1],
		"max_position_error_m": max_error, "max_error_at_s": max_error_time,
		"first_over_1cm_s": first_cm, "first_over_1m_s": first_meter,
	}))
	quit(0)


func _restore(car: DynamicsBody, k: int) -> void:
	var rotation := Quaternion(data.quat_x[k], data.quat_y[k], data.quat_z[k], data.quat_w[k]).normalized()
	var pose := Transform3D(Basis(rotation), Vector3(data.pos_x[k], data.pos_y[k], data.pos_z[k]))
	var wheel_states := []
	for wheel in WHEEL_NAMES:
		var values := []
		for field in WHEEL_FIELDS:
			values.append(data["%s_%s" % [wheel, field]][k])
		wheel_states.append(values)
	car.restore_state(pose, Vector3(data.vel_x[k], data.vel_y[k], data.vel_z[k]),
		Vector3(data.ang_vel_x[k], data.ang_vel_y[k], data.ang_vel_z[k]), wheel_states)
	car.engine.omega = data.engine_rad_s[k]
	car.engine.running = data.engine_running[k] > 0.5
	car.engine.starting = data.engine_starting[k] > 0.5
	car.steering.angle = data.steer_angle_rad[k]


func _apply_controls(car: DynamicsBody, k: int) -> void:
	var controls := car.controls
	controls.steering = data.input_steering[k]
	controls.throttle = data.input_throttle[k]
	controls.brake = data.input_brake[k]
	controls.clutch_pedal = data.input_clutch[k]
	controls.parking = data.parking[k] > 0.5
	controls.parked = data.parked[k] > 0.5
	controls.automatic_clutch = data.auto_clutch[k] > 0.5
	controls.shift_remaining = data.shift_remaining_s[k]
	controls.input_device = int(data.input_device[k])
	car.transmission.gear = int(data.gear[k])


func _window(args: Dictionary, hz: int) -> Array:
	if args.has("marker"):
		var marker := int(args.marker)
		for k in row_count:
			if int(data.marker[k]) == marker:
				var before := roundi(float(args.get("pre", "3")) * hz)
				var after := roundi(float(args.get("post", "2")) * hz)
				return [maxi(0, k - before), mini(row_count, k + after + 1)]
		return []
	var first := 0
	var last := row_count
	if args.has("from"):
		first = _row_at(float(args.from))
	if args.has("to"):
		last = mini(row_count, _row_at(float(args.to)) + 1)
	return [first, last] if first < last else []


func _row_at(time: float) -> int:
	for k in row_count:
		if data.time_s[k] >= time - 0.0005:
			return k
	return row_count


func _read_rows(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return "Cannot open " + path
	var header := file.get_csv_line()
	var fields := PackedStringArray(STATE_FIELDS)
	for wheel in WHEEL_NAMES:
		for field in WHEEL_FIELDS:
			fields.append("%s_%s" % [wheel, field])
	var columns := {}
	for field in fields:
		var index := header.find(field)
		if index < 0:
			return "Recording lacks column %s (recorded before replay support?)" % field
		columns[field] = index
		data[field] = PackedFloat64Array()
	while file.get_position() < file.get_length():
		var row := file.get_csv_line()
		if row.size() < header.size():
			break
		for field in fields:
			data[field].append(row[columns[field]].to_float())
		row_count += 1
	return "" if row_count > 0 else "Recording has no rows"


func _read_meta(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
