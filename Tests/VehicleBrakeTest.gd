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
	var body: DynamicsBody = load("res://Tests/VehicleFixture.tscn").instantiate()
	body.position = Vector3(-12, 0.05, 5)
	track.add_child(body)
	await ticks(200)
	body.controls.parked = false
	body.transmission.gear = 0
	body.linear_velocity = Vector3(0, 0, -15)
	for wheel in body.wheels:
		wheel.omega = 15.0 / body.setup.radius
	body.controls.brake = 1.0
	var start := body.position
	var locked := false
	var load_transfer := 0.0
	var reverse_spin := false
	var stopped := 0.0
	for i in 480:
		await ticks(1)
		var front := body.wheels[0].load + body.wheels[1].load
		var rear := body.wheels[2].load + body.wheels[3].load
		load_transfer = maxf(load_transfer, front - rear)
		locked = locked or (absf(body.wheels[2].omega) < 0.05 and body.linear_velocity.length() > 3.0)
		reverse_spin = reverse_spin or body.wheels.any(func(w): return w.omega < -0.5)
		if body.linear_velocity.length() < 0.10:
			stopped = body.position.distance_to(start)
			break
	await ticks(120)
	var slope: DynamicsBody = load("res://Tests/VehicleFixture.tscn").instantiate()
	slope.position = Vector3(11.0, 0.73, -3.0)
	slope.rotation.x = -0.10
	track.add_child(slope)
	await ticks(220)
	var slope_start := slope.position
	await ticks(120)
	var slope_drift := slope.position.distance_to(slope_start)
	var slope_contacts := slope.wheels.all(func(w): return w.grounded)
	print("F slope drift in 1 s m=", slope_drift, " all contacts=", slope_contacts)
	print("F 54 km/h stop m=",stopped," lock=",locked," reverse spin=",reverse_spin,
		" load delta N=",load_transfer," remaining speed=",body.linear_velocity.length())
	quit(0 if stopped > 3.0 and stopped < 35.0 and locked and not reverse_spin
		and slope_contacts and slope_drift < 0.12 and load_transfer > 1000.0 and body.linear_velocity.length() < 0.10 else 1)
