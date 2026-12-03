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
	body.position = Vector3(25, 0.08, 12)
	track.add_child(body)
	body.controls.parked = false
	body.transmission.gear = 0
	await ticks(180)
	body.rotation.y = PI * 0.5
	body.linear_velocity = Vector3(-5, 0, 0)
	for wheel in body.wheels:
		wheel.omega = 5.0 / body.setup.radius
	body.controls.steering = 0.41
	await ticks(100)
	var yaw_rate := body.angular_velocity.y
	var speed := body.linear_velocity.length()
	var radius := speed / absf(yaw_rate)
	var left_load: float = body.wheels[0].load + body.wheels[2].load
	var right_load: float = body.wheels[1].load + body.wheels[3].load
	print("C inner=",body.wheels[0].angle," outer=",body.wheels[1].angle,
		" radius=",radius," lateral m/s²=",speed * yaw_rate, " roll=", body.rotation.z," outside load delta N=",right_load - left_load)
	quit(0 if body.wheels[0].angle > body.wheels[1].angle and yaw_rate > 0.15 and radius > 7.0 and radius < 18.0 and right_load - left_load > 100.0 and absf(body.rotation.z) > 0.001 else 1)
