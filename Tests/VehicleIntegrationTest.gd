extends SceneTree

func _initialize() -> void:
	if "--60" in OS.get_cmdline_user_args():
		Engine.physics_ticks_per_second = 60
	call_deferred("run")

func ticks(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame

func key(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(action: String) -> void:
	key(action, true)
	await ticks(0.035)
	key(action, false)
	await ticks(0.035)

func run() -> void:
	Input.use_accumulated_input = false
	var main: Node3D = load("res://Scenes/World/Main.tscn").instantiate()
	root.add_child(main)
	var car: DriveableVehicle = main.get_node("S1E2")
	if DisplayServer.get_name() == "headless":
		car.engine_audio.stream = null
	var player: LongCrestPlayer = main.get_node("Player")
	await ticks(1.8)
	var ray: RayCast3D = player.get_node("Head/InteractionRay")
	ray.force_raycast_update()
	print("H entry ray=", ray.get_collider(), " parked drift m/s=", car.linear_velocity.length())
	await tap("interact")
	if not player.driving or not player.body_collision.disabled:
		print("FAIL H boarding")
		quit(1)
		return
	await tap("vehicle_camera")
	var chase := car.chase_camera.current
	await tap("vehicle_camera")
	var cockpit := car.cockpit_camera.current
	await tap("wheelhouse_view")
	var wheelhouse_open := car.wheelhouse.visible and car.wheelhouse.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS
	await tap("vehicle_camera")
	var wheelhouse_chase := car.wheelhouse.visible and car.chase_camera.current
	await tap("vehicle_camera")
	await tap("wheelhouse_corner")
	await tap("wheelhouse_lines")
	var wheelhouse_ok: bool = (wheelhouse_open and wheelhouse_chase and car.wheelhouse.corner == 1 and car.wheelhouse.skeleton
		and car.wheelhouse.camera.cull_mask == car.wheelhouse.PIPE_LAYER)
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png("/tmp/longcrest-wheelhouse-lines.png")
	await tap("wheelhouse_lines")
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.save_png("/tmp/longcrest-wheelhouse-mesh.png")
	await tap("wheelhouse_view")
	await tap("vehicle_telemetry")
	await tap("vehicle_vectors")
	await tap("vehicle_record")
	var telemetry: Node = car.get_node("Telemetry")
	var debug_hud: bool = telemetry.panel.visible and telemetry.vectors.visible and telemetry.recording != null
	var start := car.position
	var count := 0
	var sum_usec := 0.0
	var peak_usec := 0.0
	var pitch := 0.0
	var roll := 0.0
	var grip := 0.0
	var finite := true
	var road := false
	key("vehicle_throttle", true)
	for i in range(roundi(1.4 * Engine.physics_ticks_per_second)):
		await physics_frame
		count += 1
		sum_usec += car.step_usec
		peak_usec = maxf(peak_usec, car.step_usec)
		pitch = maxf(pitch, absf(car.rotation.x))
		roll = maxf(roll, absf(car.rotation.z))
		finite = finite and car.position.is_finite() and car.linear_velocity.is_finite() and is_finite(car.engine.omega)
		for wheel in car.wheels:
			road = road or (wheel.surface_body != null and str(wheel.surface_body.get_path()).contains("/Road/"))
			finite = finite and is_finite(wheel.omega) and is_finite(wheel.load)
			grip = maxf(grip, wheel.usage)

	key("vehicle_throttle", false)
	await tap("vehicle_record")
	await tap("vehicle_vectors")
	await tap("vehicle_telemetry")
	var distance := car.position.distance_to(start)
	var speed := car.linear_velocity.length()
	await tap("interact")
	var safe_moving := player.driving
	await tap("vehicle_recover")
	await ticks(1.5)
	var reset := car.position.distance_to(car.recovery_transform.origin) < 0.32
	var obstacle := StaticBody3D.new()
	var coll := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE
	coll.shape = box
	obstacle.add_child(coll)
	main.add_child(obstacle)
	obstacle.global_position = car.get_node("ExitPoint").global_position
	await ticks(0.08)
	await tap("interact")
	var blocked := player.driving
	obstacle.queue_free()
	await ticks(0.08)
	await tap("interact")
	await ticks(0.20)
	var exit_ok := not player.driving and not player.body_collision.disabled and player.is_on_floor()
	print("H hz=",Engine.physics_ticks_per_second," distance m=",distance," speed m/s=",speed,
		" pitch deg=",rad_to_deg(pitch)," roll deg=",rad_to_deg(roll)," max grip=",grip,
		" force callback mean/peak µs=",sum_usec / count,"/",peak_usec)
	print("H road=",road," finite=",finite," cockpit/chase=",cockpit,"/",chase,
		" debug=",debug_hud," wheelhouse=",wheelhouse_ok," moving/blocked exit safe=",safe_moving,"/",blocked,
		" reset=",reset," exit=",exit_ok)
	var passed := (distance > 3.0 and speed > 4.0 and finite and car.reduced_suspension and grip <= 1.0001 and road
		and cockpit and chase and debug_hud and wheelhouse_ok and safe_moving and blocked and reset and exit_ok)
	main.queue_free()
	await ticks(0.1)
	quit(0 if passed else 1)
