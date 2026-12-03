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
	body.position = Vector3(-6, 0.08, 0)
	track.add_child(body)
	body.controls.parked = false
	body.transmission.gear = 0
	await ticks(200)
	var rest := body.linear_velocity.length()
	body.linear_velocity = Vector3(0, 0, -5)
	for wheel in body.wheels:
		wheel.omega = 5.0 / body.setup.radius
	var initial_energy := kinetic_energy(body)
	var peak_energy := initial_energy
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		peak_energy = maxf(peak_energy, kinetic_energy(body))
	var speed := -body.linear_velocity.z
	var rolling_error := absf(body.wheels[0].omega * body.setup.radius - speed)
	body.linear_velocity = Vector3(2, 0, 2)
	for wheel in body.wheels:
		wheel.omega = 0.0
	await ticks(4)
	var reverse_force: float = body.wheels[0].fx
	var lateral_force: float = body.wheels[0].fy
	var usage: float = body.wheels[0].usage
	print("B rest=",rest," roll speed=",speed," error=",rolling_error," reverse Fx=",reverse_force," Fy=",lateral_force," usage=",usage," peak energy ratio=",peak_energy / initial_energy)
	quit(0 if rest < 0.06 and speed > 3.5 and speed < 5.05 and rolling_error < 0.2 and reverse_force > 0 and lateral_force < 0 and usage <= 1.00001 and peak_energy <= initial_energy * 1.005 else 1)

func kinetic_energy(body: DynamicsBody) -> float:
	var angular := body.global_basis.inverse() * body.angular_velocity
	var energy := 0.5 * (body.mass * body.linear_velocity.length_squared()
		+ angular.dot(body.setup.inertia * angular))
	for i in body.wheels.size():
		energy += 0.5 * body.setup.wheel_inertia[i] * body.wheels[i].omega ** 2
	return energy
