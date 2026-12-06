extends SceneTree
# Racing wheel steering: road angle = handwheel / ratio with no rate limit,
# clamped at the rack lock with the remainder reported for the soft lock.
# Keyboard commands keep the rate limit.

func _initialize() -> void:
	if "--60" in OS.get_cmdline_user_args():
		Engine.physics_ticks_per_second = 60
	call_deferred("run")

func run() -> void:
	var track: Node3D = load("res://Tests/VehicleTrack.tscn").instantiate()
	root.add_child(track)
	var body: RigidBody3D = load("res://Tests/VehicleFixture.tscn").instantiate()
	body.position = Vector3(25, 0.08, 12)
	track.add_child(body)
	await physics_frame
	var setup: VehicleSetup = body.setup
	var controls: DynamicsController = body.controls
	var lock := DynamicsSteering.lock_angle(setup)
	var ok := true

	controls.input_device = DynamicsController.InputDevice.STEERING_WHEEL
	var handwheel := deg_to_rad(-90.0)
	controls.apply_wheel(handwheel, setup)
	await physics_frame
	var expected := handwheel / setup.steering_ratio
	print("wheel 90R: angle=", body.steering.angle, " expected=", expected, " excess=", controls.handwheel_excess)
	ok = ok and absf(body.steering.angle - expected) < 1e-5 and controls.handwheel_excess == 0.0
	ok = ok and body.wheels[1].angle < body.wheels[0].angle and body.wheels[0].angle < 0.0

	handwheel = lock * setup.steering_ratio + deg_to_rad(30.0)
	controls.apply_wheel(handwheel, setup)
	await physics_frame
	print("wheel past left lock: angle=", body.steering.angle, " lock=", lock, " excess_deg=", rad_to_deg(controls.handwheel_excess))
	ok = ok and absf(body.steering.angle - lock) < 1e-5 and absf(controls.handwheel_excess - deg_to_rad(30.0)) < 1e-5

	controls.input_device = DynamicsController.InputDevice.KEYBOARD
	controls.steering = -1.0
	var before: float = body.steering.angle
	await physics_frame
	var limit_step := setup.steering_rate / Engine.physics_ticks_per_second
	print("keyboard step: ", before - body.steering.angle, " rate limit=", limit_step)
	ok = ok and absf(before - body.steering.angle - limit_step) < 1e-5
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
