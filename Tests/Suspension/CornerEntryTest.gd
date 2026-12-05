extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var hz := 60 if "--60" in OS.get_cmdline_user_args() else 120
	Engine.physics_ticks_per_second = hz
	var ground := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	collision.shape = WorldBoundaryShape3D.new()
	ground.add_child(collision)
	root.add_child(ground)
	var car: DriveableVehicle = preload("res://Scenes/Vehicles/S1E2.tscn").instantiate()
	car.position.y = 0.08
	root.add_child(car)
	for i in 2 * hz:
		await physics_frame
	car.controls.parked = false
	car.transmission.gear = 0
	car.linear_velocity = Vector3.FORWARD * 20
	for wheel in car.wheels:
		wheel.omega = 20 / car.setup.radius
	car.controls.steering = -1 if "--right" in OS.get_cmdline_user_args() else 1
	var peak := 0.0
	var yaw := 0.0
	for i in 3 * hz:
		await physics_frame
		peak = maxf(peak, rad_to_deg(acos(clampf(car.global_basis.y.y, -1, 1))))
		yaw += absf(car.angular_velocity.y) / hz
	print("corner hz=", hz, " steer=", car.controls.steering, " peak_tilt_deg=", peak, " yaw_deg=", rad_to_deg(yaw))
	quit(0 if peak < 45 and yaw > 0.2 else 1)
