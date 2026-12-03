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
	var torque_balanced := absf(body.wheels[3].drive_torque - drive) < 0.001
	var rpm_before: float = body.engine.omega
	var roll_started := absf(body.rotation.x) > 0.002
	body.transmission.gear = 2
	body.controls.shift_remaining = 0.20
	var rpm_after: float = body.engine.omega
	await ticks(100)
	print("E first m/s=",v1," reverse=",vr," second=", -body.linear_velocity.z,
		" AWD Nm per wheel=",drive," continuous shaft=",rpm_before == rpm_after," pitch=",roll_started)
	quit(0 if v1 > 3.0 and vr > 2.0 and -body.linear_velocity.z > v1 and drive > 0.0
		and torque_balanced and rpm_before == rpm_after and roll_started else 1)
