extends Node3D

const WHEEL_NAMES := ["FL", "FR", "RL", "RR"]
const VEHICLE_COLUMNS := ["time_s", "speed_m_s", "engine_rad_s", "engine_Nm", "gear",
	"clutch_Nm", "clutch_slip_rad_s", "long_accel_m_s2", "lat_accel_m_s2",
	"pitch_rad", "roll_rad", "step_us"]
const WHEEL_COLUMNS := ["grounded", "omega_rad_s", "compression_m", "compression_speed_m_s",
	"antiroll_N", "Fz_N", "Fx_N", "Fy_N", "slip_ratio", "slip_angle_rad", "drive_Nm", "brake_Nm", "grip_usage"]

@onready var body: DynamicsBody = get_parent()
@onready var panel: CanvasLayer = $Overlay
@onready var label: Label = $Overlay/Values
@onready var vectors: MeshInstance3D = $Vectors

var lines := ImmediateMesh.new()
var material := StandardMaterial3D.new()
var recording: FileAccess
var elapsed := 0.0
var hud_delay := 0.0


func _ready() -> void:
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	vectors.mesh = lines
	if body is DriveableVehicle:
		body.driver_changed.connect(_driver_changed)
	set_process(false)
	set_physics_process(false)


func _unhandled_input(event: InputEvent) -> void:
	if body is DriveableVehicle and body.driver == null:
		return
	if event.is_action_pressed("vehicle_telemetry"):
		panel.visible = not panel.visible
		hud_delay = 0.0
	elif event.is_action_pressed("vehicle_vectors"):
		vectors.visible = not vectors.visible
	elif event.is_action_pressed("vehicle_record"):
		if recording == null:
			_begin_recording()
		else:
			recording.close()
			recording = null
		set_physics_process(recording != null)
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
	elapsed += delta
	var row := _vehicle_row(elapsed)
	for wheel in body.wheels:
		row.append_array(_wheel_row(wheel))
	recording.store_csv_line(PackedStringArray(row))


func _driver_changed(occupied: bool) -> void:
	if occupied:
		return
	if recording != null:
		recording.close()
		recording = null
	panel.hide()
	vectors.hide()
	set_process(false)
	set_physics_process(false)


func _exit_tree() -> void:
	if recording != null:
		recording.close()


func _begin_recording() -> void:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var path := "user://vehicle_%s_%d.csv" % [stamp, Time.get_ticks_msec()]
	recording = FileAccess.open(path, FileAccess.WRITE)
	if recording == null:
		push_warning("Could not write vehicle telemetry: %s" % FileAccess.get_open_error())
		return
	var columns := PackedStringArray(VEHICLE_COLUMNS)
	for wheel in WHEEL_NAMES:
		for field in WHEEL_COLUMNS:
			columns.append("%s_%s" % [wheel, field])
	recording.store_csv_line(columns)
	elapsed = 0.0
	print("Vehicle telemetry: ", ProjectSettings.globalize_path(path))


func _vehicle_row(time: float) -> Array:
	var attitude := body.global_basis.get_euler()
	return [time, body.linear_velocity.length(), body.engine.omega, body.engine.torque,
		body.transmission.gear, body.clutch.torque, body.clutch.slip,
		-body.acceleration_local.z, body.acceleration_local.x, attitude.x, attitude.z, body.step_usec]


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
