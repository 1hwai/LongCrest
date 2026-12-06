extends RefCounted

# Estimated pneumatic trail in metres and steering gain. Positive device
# output is calibrated toward the right, positive chassis yaw is left.
var process := {}
var elapsed := 0.0

func begin() -> void:
	var binary := "longcrest_wheel.exe" if OS.get_name() == "Windows" else "longcrest_wheel"
	var path := ProjectSettings.globalize_path("res://Native/WheelFeedback").path_join(binary)
	if not OS.has_feature("editor"):
		path = OS.get_executable_path().get_base_dir().path_join(binary)
	if FileAccess.file_exists(path):
		process = OS.execute_with_pipe(path, [], false)

func stop() -> void:
	if process.has("stdio"):
		process.stdio.close()
	process.clear()

func update(car: DynamicsBody, dt: float) -> void:
	if process.is_empty():
		return
	elapsed += dt
	if elapsed < 0.016:
		return
	elapsed = 0
	if not OS.is_process_running(process.pid):
		stop()
		return
	var torque := 0.0
	for i in 2:
		var wheel := car.wheels[i]
		if wheel.grounded:
			var basis := car.global_basis * Basis(Vector3.UP, wheel.angle)
			var forward := (-basis.z).slide(wheel.normal).normalized()
			var right := forward.cross(wheel.normal).normalized()
			var normal_force := wheel.support_force if car.unsprung_dynamics_enabled else wheel.normal * wheel.load
			var force_at_patch := normal_force + forward * wheel.fx + right * wheel.fy
			if i < car.reduced_corners.size():
				var corner := car.reduced_corners[i]
				var ball := car.to_global(corner.upright_pose * corner.ball_in_upright)
				var axis := ball.direction_to(car.to_global(corner.tower))
				torque += (wheel.contact - ball).cross(force_at_patch).dot(axis)
			torque += (-forward * 0.035).cross(right * wheel.fy).dot(car.global_basis.y)
	var settings: Dictionary = car.get_node("/root/DriveInput").settings
	var gain := float(settings.ffb_gain)
	var device_sign := -1.0 if settings.ffb_invert else 1.0
	var force := clampf(-gain * torque / 90.0, -0.65, 0.65)
	# Past the rack lock the handwheel meets a stop that reaches full force
	# over `soft_lock_degrees`; positive excess is left, so push right.
	var soft_lock := deg_to_rad(float(ProjectSettings.get_setting("driving/ffb/soft_lock_degrees", 10.0)))
	force = device_sign * clampf(force + car.controls.handwheel_excess / soft_lock, -1.0, 1.0)
	var amplitude := 0.02 if car.engine.running else 0.0
	var period := 1000.0 * TAU / maxf(car.engine.omega * 2.5, 1.0)
	if not DisplayServer.window_is_focused():
		force = 0.0
		amplitude = 0.0
	process.stdio.store_string("%f %f %f\n" % [force, amplitude, period])
