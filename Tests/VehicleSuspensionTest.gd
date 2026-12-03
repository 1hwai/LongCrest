extends SceneTree

func _initialize() -> void:
	if "--60" in OS.get_cmdline_user_args():
		Engine.physics_ticks_per_second = 60
	call_deferred("run")

func ticks(n: int) -> void:
	for i in maxi(1, roundi(n * Engine.physics_ticks_per_second / 120.0)):
		await physics_frame

func run() -> void:
	var track: Node3D = load("res://Tests/VehicleTrack.tscn").instantiate()
	root.add_child(track)
	var body: RigidBody3D = load("res://Tests/VehicleFixture.tscn").instantiate()
	body.position.y = 1.3
	track.add_child(body)
	body.controls.parked = false
	body.transmission.gear = 0
	await ticks(6)
	var airborne: bool = body.wheels.all(func(w): return not w.grounded and w.load == 0.0)
	await ticks(360)
	var load_sum := 0.0
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		for wheel in body.wheels:
			load_sum += float(wheel.load)
	load_sum /= Engine.physics_ticks_per_second
	var expected := body.mass * 9.81
	print("A airborne=", airborne, " height=", body.position.y, " load=", load_sum, " expected=", expected, " speed=", body.linear_velocity.length())
	var stable := body.linear_velocity.length() < 0.08
	var flat_load_ok := absf(load_sum - expected) < expected * 0.04
	body.queue_free()
	await ticks(2)
	var bump_car: RigidBody3D = load("res://Tests/VehicleFixture.tscn").instantiate()
	bump_car.position = Vector3(0, 0.04, -6)
	track.add_child(bump_car)
	bump_car.controls.parked = false
	bump_car.transmission.gear = 0
	await ticks(90)
	bump_car.linear_velocity = Vector3(0, 0, -4)
	var excursion := 0.0
	for i in 150:
		await ticks(1)
		excursion = maxf(excursion, absf(bump_car.linear_velocity.y))
	await ticks(160)
	print("A bump peak vertical speed=", excursion, " tail=", absf(bump_car.linear_velocity.y))
	quit(0 if excursion > 0.08 and absf(bump_car.linear_velocity.y) < 0.12 and stable and flat_load_ok and airborne else 1)
