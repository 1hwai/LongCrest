extends SceneTree

func _initialize() -> void:
	if "--60" in OS.get_cmdline_user_args():
		Engine.physics_ticks_per_second = 60
	call_deferred("run")

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func run() -> void:
	var track: Node3D = load("res://Tests/VehicleTrack.tscn").instantiate()
	root.add_child(track)
	var body: DynamicsBody = load("res://Tests/VehicleFixture.tscn").instantiate()
	body.position = Vector3(-6, 0.04, 0)
	track.add_child(body)
	await ticks(2 * Engine.physics_ticks_per_second)
	var on := await sample(body, true)
	# Keep the bare rigid body above the road without wheel support. Baseline
	# retains the same scene, collision proxies, and physics tick scheduling.
	body.gravity_scale = 0.0
	var off := await sample(body, false)
	print("Benchmark ", Engine.physics_ticks_per_second, " Hz, physics on/off wall µs per tick=",
		on.x, "/",off.x," active solver µs=", on.y, " delta=", on.x - off.x)
	quit()

func sample(body: DynamicsBody, enabled: bool) -> Vector2:
	body.dynamics_enabled = enabled
	await ticks(60)
	const COUNT := 2000
	var start := Time.get_ticks_usec()
	var sum := 0.0
	for i in COUNT:
		await physics_frame
		if enabled:
			sum += body.step_usec
	return Vector2(float(Time.get_ticks_usec() - start) / COUNT, sum / COUNT)
