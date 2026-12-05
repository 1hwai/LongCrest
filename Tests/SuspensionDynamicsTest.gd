extends SceneTree

const FIXTURE = preload("res://Tests/VehicleFixture.tscn")
const FINLAND = "res://Scenes/World/FinlandWorld.tscn"
const CAR = "res://Scenes/Vehicles/S1E2.tscn"
const NAMES := ["FL", "FR", "RL", "RR"]
const CASES := ["drop50", "heave10", "roll10", "pitch5", "pitch10", "pitch18", "finland18", "edge12", "overlap"]
const BODY_COLUMNS := ["t", "y", "vy", "ay", "pitch", "roll", "pitch_rate", "roll_rate",
	"speed", "chassis_contacts", "chassis_surface", "x", "z"]
const WHEEL_COLUMNS := ["grounded", "compression", "compression_speed", "spring", "damper", "bump",
	"load", "point_x", "point_y", "point_z", "normal_x", "normal_y", "normal_z", "projection",
	"fraction", "pose_error", "surface", "loss_count", "air_time", "unsprung_mass",
	"unsprung_compression", "unsprung_speed", "unsprung_acceleration", "tire_compression"]

var hz := 120
var variant := "current"
var output := "/tmp/longcrest-suspension"
var gravel := false
var only_case := ""
var failed := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	hz = 60 if "--60" in args else 120
	gravel = "--gravel" in args
	for arg in args:
		if arg.begins_with("--tag="):
			variant = arg.trim_prefix("--tag=")
		elif arg.begins_with("--case="):
			only_case = arg.trim_prefix("--case=")
		elif arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	Engine.physics_ticks_per_second = hz
	call_deferred("run")


func run() -> void:
	if not only_case.is_empty() and only_case not in CASES:
		push_error("Unknown suspension case: " + only_case)
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	for kind in CASES:
		if only_case.is_empty() or only_case == kind:
			await run_case(kind)
	quit(1 if failed else 0)


func tick(count: int) -> void:
	for i in count:
		await physics_frame


func run_case(kind: String) -> void:
	var real_world := kind.begins_with("finland") or kind.begins_with("edge")
	var arena := Node3D.new()
	root.add_child(arena)
	if real_world:
		var world: Node3D = load(FINLAND).instantiate()
		if "--rigid-gravel" in OS.get_cmdline_user_args():
			world.set("gravel_stiffness", 0.0)
		arena.add_child(world)
	else:
		surface(arena, "Flat", Vector3(0, -0.5, 0), Vector3(100, 1, 160))
	var body: DynamicsBody = load(CAR).instantiate() if real_world else FIXTURE.instantiate()
	if "--finland" in OS.get_cmdline_user_args():
		body.setup = preload("res://Assets/Vehicles/QuattroS1E2/DynamicsFinland.tres")
	elif gravel:
		body.setup = load("res://Assets/Vehicles/QuattroS1E2/DynamicsGravel.tres")
	body.max_contacts_reported = 16
	body.contact_monitor = true
	body.position.y = 0.10
	var target_speed := 0.0
	if real_world:
		body.position = Vector3(-4829.184, 166.178, 6534.904)
		body.rotation.y = deg_to_rad(-8)
		if kind == "edge12":
			body.rotation.y = PI * 0.5
		target_speed = 12.0 if kind == "edge12" else 18.0
	elif kind == "heave10":
		surface(arena, "FrontRidge", Vector3(0, -0.04, -7.0), Vector3(6, 0.24, 0.55))
		surface(arena, "RearRidge", Vector3(0, -0.04, -7.0 + 2.1892), Vector3(6, 0.24, 0.55))
		target_speed = 10.0
	elif kind == "roll10":
		surface(arena, "LeftRidge", Vector3(-0.7675, -0.04, -7.0), Vector3(0.55, 0.24, 0.55))
		target_speed = 10.0
	elif kind.begins_with("pitch"):
		surface(arena, "Ridge", Vector3(0, -0.04, -7.0), Vector3(6, 0.24, 0.55))
		target_speed = float(kind.trim_prefix("pitch"))
	arena.add_child(body)
	body.transmission.gear = 0
	await tick(3 * hz)
	var static_loads := PackedFloat64Array([0, 0, 0, 0])
	var static_travel := PackedFloat64Array([0, 0, 0, 0])
	for sample in hz:
		await physics_frame
		for i in body.wheels.size():
			static_loads[i] += body.wheels[i].load * body.wheels[i].normal.y / hz
			static_travel[i] += body.wheels[i].compression / hz
	var equilibrium := body.position.y
	if kind == "drop50":
		audit(body, static_loads, static_travel)
	if kind == "edge12":
		audit_boundary(body)
	if kind == "drop50":
		body.position.y += 0.05
	elif kind == "overlap":
		body.position.y -= 0.30
	if target_speed > 0.0:
		body.controls.parked = false
		body.linear_velocity = -body.global_basis.z * target_speed
		for wheel in body.wheels:
			wheel.omega = target_speed / body.setup.radius
	var previous_v := body.linear_velocity.y
	var past := [true, true, true, true]
	var losses := [0, 0, 0, 0]
	var airtime := [0.0, 0.0, 0.0, 0.0]
	var detected_overlap := false
	var file := FileAccess.open("%s/%s_%d_%s.csv" % [output, variant, hz, kind], FileAccess.WRITE)
	if file == null:
		push_error("Could not open suspension CSV: %s" % FileAccess.get_open_error())
		failed = true
		arena.queue_free()
		await tick(2)
		return
	var columns := PackedStringArray(BODY_COLUMNS)
	for name in NAMES:
		for field in WHEEL_COLUMNS:
			columns.append("%s_%s" % [name, field])
	file.store_csv_line(columns)
	for frame in 4 * hz:
		await physics_frame
		var euler := body.rotation
		var local_angular := body.global_basis.inverse() * body.angular_velocity
		var v := body.linear_velocity
		var bodies := body.get_colliding_bodies()
		var row: Array = [float(frame + 1) / hz, body.position.y - equilibrium, v.y,
			(v.y - previous_v) * hz, euler.x, euler.z, local_angular.x, local_angular.z,
			v.length(), bodies.size(), surface_name(bodies[0]) if not bodies.is_empty() else "",
			body.position.x, body.position.z]
		previous_v = v.y
		for i in body.wheels.size():
			var w := body.wheels[i]
			if not w.grounded:
				losses[i] += int(past[i])
				airtime[i] += 1.0 / hz
			past[i] = w.grounded
			detected_overlap = detected_overlap or (w.grounded and w.cast_fraction == 0.0)
			failed = failed or not is_finite(w.load) or w.load < 0.0
			var hit := w.surface_body
			row.append_array([int(w.grounded), w.compression, w.compression_speed,
				w.spring_force, w.damper_force, w.bump_force, w.load,
				w.contact.x, w.contact.y, w.contact.z, w.normal.x, w.normal.y, w.normal.z,
				w.projection, w.cast_fraction, w.cast_pose_error, surface_name(hit), losses[i], airtime[i],
				w.unsprung_mass, w.unsprung_compression, w.unsprung_speed, w.unsprung_acceleration,
				w.tire_compression])
		file.store_csv_line(PackedStringArray(row))
	file.close()
	if kind == "overlap" and variant != "baseline":
		failed = failed or not detected_overlap or absf(body.position.y - equilibrium) > 0.04
	print(variant, " ", hz, " ", kind, " final position ", body.position,
		" max losses ", losses, " airtime ", airtime)
	arena.queue_free()
	await tick(2)


func audit(body: DynamicsBody, loads: PackedFloat64Array, travel: PackedFloat64Array) -> void:
	var setup := body.setup
	var material := body.physics_material_override
	var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
	var actual_tensor := Basis.IDENTITY
	if state != null:
		var axes := state.transform.basis
		actual_tensor = axes.transposed() * state.inverse_inertia_tensor.inverse() * axes
	var corner_mass := 0.0
	for wheel in body.wheels:
		corner_mass += wheel.unsprung_mass
	var total_support := loads[0] + loads[1] + loads[2] + loads[3]
	print("AUDIT ", hz, " Hz sprung_mass=", body.mass, " unsprung_mass=", corner_mass,
		" modeled_total=", body.mass + corner_mass, " configured_total=", setup.mass,
		" sprung_com=", body.center_of_mass, " sprung_inertia_diagonal=", body.inertia,
		" runtime_inertia_local=", actual_tensor, " bounce=", material.bounce if material != null else 0.0)
	print("AUDIT support_N=", total_support, " expected_weight_N=", setup.mass * 9.81,
		" error_percent=", (total_support / (setup.mass * 9.81) - 1.0) * 100.0)
	var axle_load := Vector2.ZERO
	for i in body.wheels.size():
		var axle := 0 if i < 2 else 1
		var supported := loads[i] / 9.81
		axle_load[axle] += loads[i]
		var k := setup.spring[axle]
		var critical := 2.0 * sqrt(k * supported)
		print("AUDIT ", NAMES[i], " Fz=", loads[i], " kg=", supported,
			" k_wheel=", k, " c_comp/reb=", setup.compression[axle], "/", setup.relaxation[axle],
			" effective_ratio=1, preload_N=0, stroke=",setup.bump + setup.rebound," compression=", travel[i],
			" bump/rebound_remaining=", setup.bump - travel[i], "/", setup.rebound + travel[i],
			" bump_rate=", setup.bump_stop_rate, " Hz=", sqrt(k / supported) / TAU,
			" zeta=", Vector2(setup.compression[axle], setup.relaxation[axle]) / critical)
		print("AUDIT ", NAMES[i], " unsprung_m=", body.wheels[i].unsprung_mass,
			" q_m=", body.wheels[i].unsprung_compression, " qdot_mps=", body.wheels[i].unsprung_speed,
			" qddot_mps2=", body.wheels[i].unsprung_acceleration,
			" tire_delta_m=", body.wheels[i].tire_compression)
	print("AUDIT axle_load_N=", axle_load, " tire_k_Npm=", setup.tire_radial_stiffness,
		" tire_c_Nspm=", setup.tire_radial_damping, " antiroll_Npm=", setup.anti_roll_bar)


func surface(arena: Node3D, label: String, at: Vector3, dimensions: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.position = at
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	collider.shape = box
	body.add_child(collider)
	arena.add_child(body)


func surface_name(node: Object) -> String:
	if node is Node:
		var path := str(node.get_path())
		if path.contains("/Road/"):
			return "road"
		if path.contains("/Terrain/"):
			return "terrain"
		return str(node.name)
	return ""


func audit_boundary(body: DynamicsBody) -> void:
	var state := body.get_world_3d().direct_space_state
	var both := 0
	var missing := 0
	var roads := 0
	var terrain := 0
	var bounces := {}
	for i in 201:
		var at := Vector3(-4829.184 + (i - 100) * 0.08, 166.1, 6534.904)
		var ray := PhysicsRayQueryParameters3D.create(at + 3.0 * Vector3.UP, at - 3.0 * Vector3.UP, 1)
		var hit := state.intersect_ray(ray)
		if hit.is_empty():
			missing += 1
			continue
		var first := surface_name(hit.collider)
		roads += int(first == "road")
		terrain += int(first == "terrain")
		if first not in bounces and hit.collider is StaticBody3D:
			var material: PhysicsMaterial = hit.collider.physics_material_override
			bounces[first] = material.bounce if material != null else 0.0
		ray.exclude = [hit.rid]
		ray.to = hit.position - Vector3.UP * 0.5
		var second := state.intersect_ray(ray)
		if not second.is_empty() and surface_name(second.collider) != first:
			both += 1
	print("BOUNDARY 201 probes road=",roads," terrain=",terrain," missing=",missing," dual surface within 0.5m=",both," surface bounce=",bounces)
