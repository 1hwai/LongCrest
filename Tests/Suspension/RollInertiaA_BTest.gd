extends SceneTree
## Same one-wheel bump input with anti-roll coupling enabled and disabled.

const TRACK := preload("res://Tests/VehicleTrack.tscn")
const CAR := preload("res://Tests/VehicleFixture.tscn")

var hz := 120
var old_split := false
var inertia_only := false
var antiroll_disabled := false
var peak_roll := 0.0
var peak_roll_rate := 0.0
var peak_vertical_accel := 0.0
var minimum_up_dot := 1.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	hz = 60 if "--60" in args else 120
	old_split = "--old-split" in args
	inertia_only = "--correct-inertia-only" in args
	antiroll_disabled = "--no-arb" in args
	Engine.physics_ticks_per_second = hz
	call_deferred("_run")


func _run() -> void:
	var track: Node3D = TRACK.instantiate()
	root.add_child(track)
	# A short raised box under only the left-front tire path.
	_add_bump(track, Vector3(-0.77, 0.10, -15.0), Vector3(0.48, 0.20, 0.8))
	var car: DynamicsBody = CAR.instantiate()
	var setup: VehicleSetup = car.setup.duplicate(true)
	if old_split or inertia_only:
		setup.sprung_mass = 1044.965
		setup.sprung_center_of_mass = Vector3(0.01475771, 0.62860663, 0.04522037)
		setup.sprung_inertia = (Vector3(1564.34052, 1691.32896, 378.31178)
			if inertia_only else Vector3(1392.9641, 1459.021, 291.02535))
		setup.unsprung_masses = PackedFloat32Array([33.0, 33.0, 33.0, 33.0])
		setup.unsprung_com_offsets = PackedVector3Array([
			Vector3(0.03233428, 0.000913237, 0.007443625),
			Vector3(-0.03233433, 0.000913256, 0.007458298),
			Vector3(0.03249136, 0.001128634, 0.005765275),
			Vector3(-0.03249188, 0.001132619, 0.005778658)])
	car.setup = setup
	if antiroll_disabled or old_split:
		setup.anti_roll_bar = Vector2.ZERO
	car.position = Vector3(0.0, 0.08, 0.0)
	track.add_child(car)
	await _ticks(2 * hz)
	car.controls.parked = false
	car.transmission.gear = 0
	car.linear_velocity = Vector3(0.0, 0.0, -12.0)
	for wheel in car.wheels:
		wheel.omega = 12.0 / car.setup.radius
	var previous_vertical_speed := car.linear_velocity.y
	for _frame in 3 * hz:
		await physics_frame
		var roll := rad_to_deg(car.rotation.z)
		var roll_rate := car.angular_velocity.dot(car.global_basis.z)
		peak_roll = maxf(peak_roll, absf(roll))
		peak_roll_rate = maxf(peak_roll_rate, absf(roll_rate))
		peak_vertical_accel = maxf(peak_vertical_accel,
			absf((car.linear_velocity.y - previous_vertical_speed) * hz))
		minimum_up_dot = minf(minimum_up_dot, car.global_basis.y.dot(Vector3.UP))
		previous_vertical_speed = car.linear_velocity.y
	var label := "old" if old_split else ("inertia-only" if inertia_only else ("no-arb" if antiroll_disabled else "current"))
	print("ROLL_A_B hz=", hz, " split=", label,
		" antiroll=", car.setup.anti_roll_bar,
		" mass=", car.mass, "+", car.setup.unsprung_masses[0], "x4",
		" inertia=", car.inertia, " peak_roll_deg=", peak_roll,
		" peak_roll_rate_rad_s=", peak_roll_rate,
		" peak_vertical_accel_m_s2=", peak_vertical_accel,
		" min_up_dot=", minimum_up_dot, " final_position=", car.position)
	quit(0 if car.global_transform.is_finite() and car.linear_velocity.is_finite() else 1)


func _ticks(count: int) -> void:
	for _frame in count:
		await physics_frame


func _add_bump(parent: Node3D, at: Vector3, dimensions: Vector3) -> void:
	var obstacle := StaticBody3D.new()
	obstacle.position = at
	var shape_node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	shape_node.shape = shape
	obstacle.add_child(shape_node)
	parent.add_child(obstacle)
