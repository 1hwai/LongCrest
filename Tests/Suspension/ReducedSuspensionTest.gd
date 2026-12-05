extends SceneTree
## Regression coverage for the reduced-coordinate suspension and tire model.

const CAR := preload("res://Scenes/Vehicles/S1E2.tscn")
var hz := 120
var finite := true
var max_constraint_error := 0.0
var step_usec_sum := 0.0
var steps := 0


func _initialize() -> void:
	if "--60" in OS.get_cmdline_user_args():
		hz = 60
	Engine.physics_ticks_per_second = hz
	call_deferred("_run")


func _run() -> void:
	var surface := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 120)
	collider.shape = box
	surface.add_child(collider)
	surface.position.y = -0.5
	root.add_child(surface)
	var car: DriveableVehicle = CAR.instantiate()
	car.position.y = 0.20
	root.add_child(car)
	await _observe(car, 3.0)
	var settled_speed := car.linear_velocity.length()
	var contacts := 0
	for wheel in car.wheels:
		contacts += int(wheel.grounded)
	var rest_error := max_constraint_error

	car.controls.parked = false
	car.engine.toggle()
	await _observe(car, 0.8)
	car.transmission.gear = 1
	car.controls.throttle = 0.55
	car.controls.steering = 0.32
	var starting := car.position
	await _observe(car, 2.4)
	var traveled := car.position.distance_to(starting)
	var speed := car.linear_velocity.length()
	var left_angle := car.wheels[0].angle
	var right_angle := car.wheels[1].angle
	car.controls.throttle = 0.0
	car.controls.brake = 1.0
	car.controls.steering = 0.0
	await _observe(car, 3.0)
	var braking_speed := car.linear_velocity.length()
	car.transmission.gear = 0
	await _observe(car, 0.5)
	car._shift(-1)
	car.controls.throttle = 0.55
	car.controls.brake = 0.0
	var reverse_direction := car.global_basis.z
	var reverse_origin := car.position
	await _observe(car, 2.4)
	var reverse_distance := (car.position - reverse_origin).dot(reverse_direction)
	car.controls.throttle = 0.0
	car.controls.brake = 1.0

	car.reset_requested = true
	car.reset_transform = Transform3D(Basis(Vector3.FORWARD, PI), Vector3(12, 1.8, 0))
	await _observe(car, 3.0)
	var inverted := car.global_basis.y.dot(Vector3.UP) < -0.85
	var airborne := 0
	for wheel in car.wheels:
		airborne += int(not wheel.grounded)
	print("Reduced suspension ", hz, "Hz: rest_m/s=", settled_speed, " contacts=", contacts,
		" steer_FL_FR_deg=", [rad_to_deg(left_angle), rad_to_deg(right_angle)],
		" drive_m=", traveled, " drive_m/s=", speed, " brake_m/s=", braking_speed,
		" reverse_m=", reverse_distance, " max_constraint_error_mm=", max_constraint_error * 1000.0,
		" settle_error_mm=", rest_error * 1000.0, " inverted=", inverted,
		" airborne=", airborne, " force_callback_us=", step_usec_sum / maxf(steps, 1))
	car.queue_free()
	await process_frame
	quit(0 if finite and contacts == 4 and settled_speed < 0.12 and traveled > 3.0
		and left_angle > right_angle and braking_speed < 0.4 and reverse_distance > 0.6
		and inverted and airborne == 4 and max_constraint_error < 0.0001 else 1)


func _observe(car: DriveableVehicle, seconds: float) -> void:
	for index in roundi(seconds * hz):
		await physics_frame
		step_usec_sum += car.step_usec
		steps += 1
		finite = finite and car.global_transform.is_finite() and car.linear_velocity.is_finite()
		for corner in car.reduced_corners:
			max_constraint_error = maxf(max_constraint_error, corner.constraint_error)
			finite = finite and corner.upright_pose.is_finite() and is_finite(corner.constraint_error)
