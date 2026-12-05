extends SceneTree

func _initialize() -> void:
	if "--60" in OS.get_cmdline_user_args():
		Engine.physics_ticks_per_second = 60
	call_deferred("run")

func ticks(n: int) -> void:
	for i in maxi(1, roundi(n * Engine.physics_ticks_per_second / 120.0)):
		await physics_frame

func spawn(track: Node3D, x: float) -> DynamicsBody:
	var body: DynamicsBody = load("res://Tests/VehicleFixture.tscn").instantiate()
	body.position = Vector3(x, 0.06, 2)
	track.add_child(body)
	body.engine.toggle()
	body.controls.parked = false
	return body

func run() -> void:
	var track: Node3D = load("res://Tests/VehicleTrack.tscn").instantiate()
	root.add_child(track)
	var body := spawn(track, -12.0)
	var reverse := spawn(track, -19.0)
	reverse.transmission.gear = -1
	await ticks(180)
	body.controls.throttle = 0.65
	reverse.controls.throttle = 0.45
	await ticks(150)
	var v1 := -body.linear_velocity.z
	var vr := reverse.linear_velocity.z
	var drive: float = body.wheels[0].drive_torque
	var rear_drive: float = body.wheels[2].drive_torque
	var torque_split_ok := is_equal_approx(drive, body.wheels[1].drive_torque) \
		and is_equal_approx(rear_drive, body.wheels[3].drive_torque) \
		and is_equal_approx(drive * 0.6, rear_drive * 0.4)
	var rpm_before: float = body.engine.omega
	var roll_started := absf(body.rotation.x) > 0.002
	body.transmission.gear = 2
	body.controls.shift_remaining = 0.20
	var rpm_after: float = body.engine.omega
	await ticks(100)
	print("E first m/s=",v1," reverse=",vr," second=", -body.linear_velocity.z,
		" AWD front/rear Nm per wheel=",drive,"/",rear_drive," continuous shaft=",rpm_before == rpm_after," pitch=",roll_started)
	quit(0 if v1 > 3.0 and vr > 2.0 and -body.linear_velocity.z > v1 and drive > 0.0
		and torque_split_ok and rpm_before == rpm_after and roll_started else 1)
