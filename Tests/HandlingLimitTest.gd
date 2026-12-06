extends SceneTree
# Limit handling on flat ground built with the Finland world's own surface
# settings (FinlandSurfaceGrip): a slow ramp steer and a fishhook.
# Pass: peak lateral acceleration stays within the surface's tire friction,
# the car reaches near that limit, and on flat loose surfaces it slides
# instead of rolling over, as rally cars do.
# Args: --60, --surface=road|terrain, --verbose

const SURFACE_SCRIPT := preload("res://Scripts/World/FinlandSurfaceGrip.gd")
const CAR := preload("res://Scenes/Vehicles/S1E2.tscn")
const G := 9.80665

var verbose := false


func _initialize() -> void:
	if "--60" in OS.get_cmdline_user_args():
		Engine.physics_ticks_per_second = 60
	verbose = "--verbose" in OS.get_cmdline_user_args()
	call_deferred("run")


func run() -> void:
	var surfaces := ["road", "terrain"]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--surface="):
			surfaces = [arg.get_slice("=", 1)]
	var ok := true
	for surface in surfaces:
		ok = await ramp_steer(surface) and ok
		ok = await fishhook(surface) and ok
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)


## Flat 400 m square of one Finland surface kind.
func make_world(surface: String) -> Node3D:
	var world := Node3D.new()
	world.set_script(SURFACE_SCRIPT)
	for group in ["Road", "Terrain"]:
		var holder := Node3D.new()
		holder.name = group
		world.add_child(holder)
		if group.to_lower() == surface:
			var body := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(400, 1, 400)
			shape.shape = box
			shape.position.y = -0.5
			body.add_child(shape)
			holder.add_child(body)
	root.add_child(world)
	return world


func spawn(world: Node3D, speed: float) -> DynamicsBody:
	var car: DynamicsBody = CAR.instantiate()
	car.position = Vector3(0, 0.1, 180)
	world.add_child(car)
	car.controls.parked = false
	car.transmission.gear = 0
	car.controls.input_device = DynamicsController.InputDevice.STEERING_WHEEL
	for i in roundi(1.0 * Engine.physics_ticks_per_second):
		await physics_frame
	car.linear_velocity = -car.global_basis.z * speed
	for wheel in car.wheels:
		wheel.omega = speed / car.setup.radius
	return car


func surface_mu(world: Node3D, car: DynamicsBody) -> float:
	var body := world.find_children("*", "StaticBody3D", true, false)[0] as Node
	return car.setup.friction * float(body.get_meta("tire_grip", 1.0))


## Tracks smoothed lateral acceleration and roll for one run.
class Probe:
	var car: DynamicsBody
	var previous := Vector3.ZERO
	var window: Array[float] = []
	var peak_lateral := 0.0
	var peak_roll := 0.0

	func _init(target: DynamicsBody) -> void:
		car = target
		previous = car.linear_velocity

	func sample(dt: float, samples: int) -> void:
		var velocity := car.linear_velocity
		var accel := (velocity - previous) / dt
		previous = velocity
		var flat := Vector3(velocity.x, 0, velocity.z)
		var lateral := 0.0
		if flat.length() > 1.0:
			var side := flat.normalized().cross(Vector3.UP)
			lateral = accel.dot(side)
		window.append(lateral)
		if window.size() > samples:
			window.pop_front()
		var mean := 0.0
		for value in window:
			mean += value
		mean /= window.size()
		peak_lateral = maxf(peak_lateral, absf(mean))
		peak_roll = maxf(peak_roll, rad_to_deg(car.global_basis.y.angle_to(Vector3.UP)))


func ramp_steer(surface: String) -> bool:
	var world := make_world(surface)
	var car := await spawn(world, 70.0 / 3.6)
	var mu := surface_mu(world, car)
	var probe := Probe.new(car)
	var hz := Engine.physics_ticks_per_second
	var lock := DynamicsSteering.lock_angle(car.setup) * car.setup.steering_ratio
	for i in roundi(5.0 * hz):
		car.controls.apply_wheel(lock * minf(1.0, float(i) / (4.0 * hz)) * 0.6, car.setup)
		await physics_frame
		probe.sample(1.0 / hz, roundi(0.25 * hz))
		if verbose and i % (hz / 4) == 0:
			print("  ramp t=%.2f v=%.1f lat_g=%.2f roll=%.1f" % [float(i) / hz, car.linear_velocity.length() * 3.6,
				probe.window.back() / G, probe.peak_roll])
	var peak_g := probe.peak_lateral / G
	var ok := peak_g <= mu * 1.05 and peak_g >= mu * 0.7 and probe.peak_roll < 45.0
	print("%s ramp steer: mu=%.2f peak lateral=%.2f g roll max=%.1f deg -> %s" % [surface, mu, peak_g, probe.peak_roll, "ok" if ok else "FAIL"])
	world.free()
	return ok


func fishhook(surface: String) -> bool:
	var world := make_world(surface)
	var car := await spawn(world, 90.0 / 3.6)
	var probe := Probe.new(car)
	var hz := Engine.physics_ticks_per_second
	var lock := DynamicsSteering.lock_angle(car.setup) * car.setup.steering_ratio
	var amplitude := 0.7 * lock
	var rate := deg_to_rad(720.0)
	var handwheel := 0.0
	for i in roundi(4.0 * hz):
		var t := float(i) / hz
		var target := amplitude if t < amplitude / rate + 0.25 else -amplitude
		handwheel = move_toward(handwheel, target, rate / hz)
		car.controls.apply_wheel(handwheel, car.setup)
		await physics_frame
		probe.sample(1.0 / hz, roundi(0.25 * hz))
		if verbose and i % (hz / 8) == 0:
			print("  hook t=%.2f v=%.1f steer=%.2f lat_g=%.2f roll=%.1f" % [t, car.linear_velocity.length() * 3.6,
				car.controls.steering, probe.window.back() / G, rad_to_deg(car.global_basis.y.angle_to(Vector3.UP))])
	var mu := surface_mu(world, car)
	var ok := probe.peak_roll < 45.0
	print("%s fishhook 90 km/h: mu=%.2f peak lateral=%.2f g roll max=%.1f deg -> %s" % [surface, mu, probe.peak_lateral / G, probe.peak_roll, "ok" if ok else "FAIL (rollover)"])
	world.free()
	return ok
