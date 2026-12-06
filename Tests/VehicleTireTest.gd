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
	var curve_ok := check_curve(body.setup)
	quit(0 if curve_ok and rest < 0.06 and speed > 3.5 and speed < 5.05 and rolling_error < 0.2 and reverse_force > 0 and lateral_force < 0 and usage <= 1.00001 and peak_energy <= initial_energy * 1.005 else 1)


# Slip curve on the reference and a loose surface: the force peaks at the
# configured slip, settles at the sliding ratio, and peak friction falls
# with load.
func check_curve(setup: VehicleSetup) -> bool:
	var wheel := DynamicsWheel.new()
	var reference := setup.mass * 9.80665 * 0.25
	var ok := true
	for surface in [[1.0, 1.0, setup.tire_sliding_ratio], [0.7, 2.0, 0.92]]:
		var ground := StaticBody3D.new()
		ground.set_meta(&"tire_slip_scale", surface[1])
		ground.set_meta(&"tire_sliding_ratio", surface[2])
		wheel.surface_body = ground
		wheel.grip = surface[0]
		var friction := []
		for load_scale in [1.0, 2.5]:
			wheel.load = reference * load_scale
			var curve = DynamicsTire.TireCurve.new(setup, wheel)
			var force := func(ratio: float, tangent: float) -> float:
				var linear := Vector2(curve.longitudinal_stiffness * ratio, curve.lateral_stiffness * tangent).length()
				return minf(linear, curve.peak_force * curve.factor(ratio, tangent)) / curve.peak_force
			var peak_angle := 0.0
			var best := 0.0
			for tenth in range(1, 900):
				var value: float = force.call(0.0, tan(deg_to_rad(tenth * 0.1)))
				if value > best:
					best = value
					peak_angle = tenth * 0.1
			var peak_ratio := 0.0
			best = 0.0
			for step in range(1, 1000):
				var value: float = force.call(step * 0.001, 0.0)
				if value > best:
					best = value
					peak_ratio = step * 0.001
			var expected_angle := rad_to_deg(atan(tan(setup.tire_peak_slip_angle) * surface[1]))
			var expected_ratio: float = setup.tire_peak_slip_ratio * surface[1]
			var sliding: float = force.call(0.0, 1e4)
			friction.append(curve.peak_force / wheel.load)
			print("B curve grip=%.2f load=%.1fx mu=%.3f lateral peak %.1f deg (%.1f) longitudinal peak %.3f (%.3f) sliding %.3f (%.2f)" % [
				surface[0], load_scale, curve.peak_force / wheel.load, peak_angle, expected_angle, peak_ratio, expected_ratio, sliding, surface[2]])
			ok = ok and absf(peak_angle - expected_angle) < 0.3 and absf(peak_ratio - expected_ratio) < 0.004
			ok = ok and absf(sliding - surface[2]) < 0.01
		ok = ok and friction[1] < friction[0]
		ground.free()
	wheel.free()
	return ok

func kinetic_energy(body: DynamicsBody) -> float:
	var angular := body.global_basis.inverse() * body.angular_velocity
	var energy := 0.5 * (body.mass * body.linear_velocity.length_squared()
		+ angular.dot(body.setup.inertia * angular))
	for i in body.wheels.size():
		energy += 0.5 * body.setup.wheel_inertia[i] * body.wheels[i].omega ** 2
	return energy
