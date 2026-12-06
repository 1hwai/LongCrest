extends Node3D

const RECORDING_DIR := "user://recordings"
const FORMAT_VERSION := 1
const WHEEL_NAMES := ["FL", "FR", "RL", "RR"]
const VEHICLE_COLUMNS := ["time_s", "speed_m_s", "engine_rad_s", "engine_Nm", "gear",
	"clutch_Nm", "clutch_slip_rad_s", "long_accel_m_s2", "lat_accel_m_s2",
	"pitch_rad", "roll_rad", "step_us", "vert_accel_m_s2"]
## State at the start of the tick and the controls applied during it. Enough to replay.
const REPLAY_COLUMNS := ["pos_x", "pos_y", "pos_z", "quat_x", "quat_y", "quat_z", "quat_w",
	"vel_x", "vel_y", "vel_z", "ang_vel_x", "ang_vel_y", "ang_vel_z",
	"input_steering", "input_throttle", "input_brake", "input_clutch", "parking", "parked",
	"auto_clutch", "shift_remaining_s", "steer_angle_rad", "engine_running", "engine_starting",
	"input_device", "recover", "marker"]
const WHEEL_COLUMNS := ["grounded", "omega_rad_s", "compression_m", "compression_speed_m_s",
	"antiroll_N", "Fz_N", "Fx_N", "Fy_N", "slip_ratio", "slip_angle_rad", "drive_Nm", "brake_Nm", "grip_usage"]

@onready var body: DynamicsBody = get_parent()
@onready var panel: CanvasLayer = $Overlay
@onready var label: Label = $Overlay/Values
@onready var vectors: MeshInstance3D = $Vectors

var lines := ImmediateMesh.new()
var material := StandardMaterial3D.new()
var recording: FileAccess
var recording_path := ""
var elapsed := 0.0
var hud_delay := 0.0
var marker_count := 0
var pending_marker := 0
var unflushed_rows := 0
var status_layer := CanvasLayer.new()
var status_label := Label.new()


func _ready() -> void:
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	vectors.mesh = lines
	status_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.2))
	status_label.add_theme_font_size_override("font_size", 22)
	status_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	status_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	status_label.offset_right = -20.0
	status_label.offset_top = 16.0
	status_layer.add_child(status_label)
	status_layer.hide()
	add_child(status_layer)
	if body is DriveableVehicle:
		body.driver_changed.connect(_driver_changed)
	var drive_input := get_node_or_null("/root/DriveInput")
	if drive_input != null:
		drive_input.action_pressed.connect(_on_drive_action)
	set_process(false)
	set_physics_process(false)


func _on_drive_action(action: String) -> void:
	if action != "record" or (body is DriveableVehicle and body.driver == null):
		return
	if recording == null:
		begin_recording()
	else:
		end_recording()


func _unhandled_input(event: InputEvent) -> void:
	if body is DriveableVehicle and body.driver == null:
		return
	# Pad shortcuts (DS4 Share, touchpad) must not fire from wheels or
	# shifters, whose button indices overlap.
	if event is InputEventJoypadButton and not Input.is_joy_known(event.device):
		return
	if event.is_action_pressed("vehicle_telemetry"):
		panel.visible = not panel.visible
		hud_delay = 0.0
	elif event.is_action_pressed("vehicle_vectors"):
		vectors.visible = not vectors.visible
	elif event.is_action_pressed("vehicle_marker"):
		if recording != null:
			marker_count += 1
			pending_marker = marker_count
			status_label.text = "REC  M%d" % marker_count
			print("Vehicle telemetry marker %d at %.2f s" % [marker_count, elapsed])
	else:
		return
	set_process(panel.visible or vectors.visible)


func _process(delta: float) -> void:
	if panel.visible:
		hud_delay -= delta
		if hud_delay <= 0.0:
			_update_hud()
			hud_delay = 0.1
	if vectors.visible:
		_draw_vectors()


func _physics_process(delta: float) -> void:
	var row := _vehicle_row(elapsed)
	row.append_array(_replay_row(pending_marker))
	pending_marker = 0
	for wheel in body.wheels:
		row.append_array(_wheel_row(wheel))
	recording.store_csv_line(PackedStringArray(row))
	elapsed += delta
	unflushed_rows += 1
	if unflushed_rows >= Engine.physics_ticks_per_second:
		recording.flush()
		unflushed_rows = 0


func _driver_changed(occupied: bool) -> void:
	if occupied:
		return
	end_recording()
	panel.hide()
	vectors.hide()
	set_process(false)
	set_physics_process(false)


func _exit_tree() -> void:
	end_recording()


## Starts a CSV recording plus a JSON sidecar (scene, vehicle, tick rate).
## Returns the CSV path, or an empty string on failure.
func begin_recording(path := "", extra_meta := {}) -> String:
	end_recording()
	if path.is_empty():
		var stamp := Time.get_datetime_string_from_system().replace(":", "-")
		path = "%s/drive_%s.csv" % [RECORDING_DIR, stamp]
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	recording = FileAccess.open(path, FileAccess.WRITE)
	if recording == null:
		push_warning("Could not write vehicle telemetry: %s" % FileAccess.get_open_error())
		return ""
	var columns := PackedStringArray(VEHICLE_COLUMNS)
	columns.append_array(PackedStringArray(REPLAY_COLUMNS))
	for wheel in WHEEL_NAMES:
		for field in WHEEL_COLUMNS:
			columns.append("%s_%s" % [wheel, field])
	recording.store_csv_line(columns)
	recording_path = path
	elapsed = float(extra_meta.get("start_time_s", 0.0))
	marker_count = 0
	pending_marker = 0
	unflushed_rows = 0
	_write_meta(path, extra_meta)
	status_label.text = "REC"
	status_layer.show()
	set_physics_process(true)
	print("Vehicle telemetry: ", ProjectSettings.globalize_path(path))
	return path


func end_recording() -> void:
	if recording == null:
		return
	recording.close()
	recording = null
	status_layer.hide()
	set_physics_process(false)
	print("Vehicle telemetry saved: ", ProjectSettings.globalize_path(recording_path))


func _write_meta(csv_path: String, extra_meta: Dictionary) -> void:
	var scene := get_tree().current_scene
	var meta := {
		"format": FORMAT_VERSION,
		"godot": Engine.get_version_info().string,
		"physics_hz": Engine.physics_ticks_per_second,
		"recorded_at": Time.get_datetime_string_from_system(),
		"scene": scene.scene_file_path if scene != null else "",
		"vehicle_path": String(scene.get_path_to(body)) if scene != null else "",
		"vehicle_scene": body.scene_file_path,
		"setup": body.setup.resource_path,
	}
	meta.merge(extra_meta, true)
	var file := FileAccess.open(csv_path.get_basename() + ".json", FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(meta, "\t"))


func _vehicle_row(time: float) -> Array:
	var attitude := body.global_basis.get_euler()
	return [time, body.linear_velocity.length(), body.engine.omega, body.engine.torque,
		body.transmission.gear, body.clutch.torque, body.clutch.slip,
		-body.acceleration_local.z, body.acceleration_local.x, attitude.x, attitude.z, body.step_usec,
		body.acceleration_local.y]


func _replay_row(marker: int) -> Array:
	var pose := body.global_transform
	var rotation := pose.basis.get_rotation_quaternion()
	var velocity := body.linear_velocity
	var spin := body.angular_velocity
	var controls := body.controls
	return [pose.origin.x, pose.origin.y, pose.origin.z, rotation.x, rotation.y, rotation.z, rotation.w,
		velocity.x, velocity.y, velocity.z, spin.x, spin.y, spin.z,
		controls.steering, controls.throttle, controls.brake, controls.clutch_pedal,
		int(controls.parking), int(controls.parked), int(controls.automatic_clutch),
		controls.shift_remaining, body.steering.angle, int(body.engine.running),
		int(body.engine.starting), controls.input_device, int(body.reset_requested), marker]


func _wheel_row(wheel: DynamicsWheel) -> Array:
	return [int(wheel.grounded), wheel.omega, wheel.compression, wheel.compression_speed,
		wheel.antiroll_force_value, wheel.load, wheel.fx, wheel.fy, wheel.slip, wheel.slip_angle,
		wheel.drive_torque, wheel.applied_brake_torque, wheel.usage]


func _update_hud() -> void:
	var row := _vehicle_row(0.0)
	var text := "%5.1f km/h  %5.0f RPM  %5.0f Nm  Gear %s\n" % [
		row[1] * 3.6, row[2] * 60.0 / TAU, row[3], row[4]]
	text += "Clutch %+.0f Nm / %+.1f rad/s    accel long %+.2f / lat %+.2f m/s²\n" % [
		row[5], row[6], row[7], row[8]]
	text += "Pitch %+.2f°  Roll %+.2f°   Dynamics %.0f µs%s\n" % [
		rad_to_deg(row[9]), rad_to_deg(row[10]), row[11], "   REC" if recording != null else ""]
	text += "       rad/s   comp m   m/s   ARB N    Fz N    Fx N    Fy N    slip   angle°    drive   brake   grip\n"
	for i in body.wheels.size():
		var w := _wheel_row(body.wheels[i])
		text += "%s %s  %6.1f  %6.3f  %+5.2f  %+6.0f  %6.0f  %+6.0f  %+6.0f  %+5.2f  %+6.1f  %+6.0f  %6.0f  %4.0f%%\n" % [
			WHEEL_NAMES[i], "+" if w[0] else "-", w[1], w[2], w[3], w[4], w[5], w[6], w[7],
			w[8], rad_to_deg(w[9]), w[10], w[11], w[12] * 100.0]
	label.text = text


func _draw_vectors() -> void:
	lines.clear_surfaces()
	lines.surface_begin(Mesh.PRIMITIVE_LINES, material)
	for wheel in body.wheels:
		var hub := wheel.hub
		_line(wheel.position, hub, Color.GOLD)
		if wheel.grounded:
			var contact := body.to_local(wheel.contact)
			var forward := (-(body.global_basis * Basis(Vector3.UP, wheel.angle)).z).slide(wheel.normal).normalized()
			var right := forward.cross(wheel.normal)
			var inverse := body.global_basis.inverse()
			_line(hub, contact, Color.WHITE)
			_line(contact, contact + inverse * wheel.normal * wheel.load * 0.00025, Color.GREEN)
			_line(contact, contact + inverse * forward * wheel.fx * 0.00025, Color.RED)
			_line(contact, contact + inverse * right * wheel.fy * 0.00025, Color.CORNFLOWER_BLUE)
	if body is DriveableVehicle:
		var car := body as DriveableVehicle
		for index in car.suspension_visuals.size():
			var rig := car.suspension_visuals[index]
			var upright := car.global_transform.affine_inverse() * car.uprights[index].global_transform
			var ball: Vector3 = upright * rig.ball_in_upright
			_line(rig.arm_inner_a, rig.arm_tip, Color.ORANGE)
			_line(rig.arm_inner_b, rig.arm_tip, Color.ORANGE)
			_line(rig.arm_tip, ball, Color.RED)
			_line(rig.strut_upper, upright * rig.lower_in_upright, Color.MAGENTA)
			_line(rig.steering_anchor, upright * rig.steering_outer_local, Color.CYAN)
			_line(rig.shaft_inner, upright * rig.shaft_outer_local, Color.VIOLET)
	lines.surface_end()


func _line(from: Vector3, to: Vector3, color: Color) -> void:
	lines.surface_set_color(color)
	lines.surface_add_vertex(from)
	lines.surface_set_color(color)
	lines.surface_add_vertex(to)
