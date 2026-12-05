class_name DynamicsWheel
extends ShapeCast3D

# Nine equal-area cells, sampled at their centers.
const PATCH_COORDS := [-2.0 / 3.0, 0.0, 2.0 / 3.0]
const PATCH_WEIGHT := 1.0 / 9.0

var patch_half_length := 0.0
var patch_sample_loads := PackedFloat32Array()
var patch_points := PackedVector3Array()
var patch_offsets := PackedVector3Array()
var patch_normals := PackedVector3Array()
var patch_velocities := PackedVector3Array()
var patch_normal_damping := PackedFloat32Array()
var patch_tire_ratios := PackedFloat32Array()
var patch_surface_travels := PackedFloat32Array()
var patch_grips := PackedFloat32Array()
var patch_bodies: Array[PhysicsBody3D] = []
var patch_query := PhysicsRayQueryParameters3D.new()
var support_force := Vector3.ZERO


var grounded := false
var hub := Vector3.ZERO
var contact := Vector3.ZERO
var normal := Vector3.UP
var ground_velocity := Vector3.ZERO
var grip := 1.0
var compression := 0.0
var compression_speed := 0.0
var load := 0.0
# Raw axial components before clamping a negative total to zero.
var spring_force := 0.0
var damper_force := 0.0
var bump_force := 0.0
var projection := 0.0
var cast_fraction := 1.0
var cast_pose_error := 0.0
var surface_body: PhysicsBody3D
var angle := 0.0
var omega := 0.0
var spin := 0.0
var fx := 0.0
var fy := 0.0
var slip := 0.0
var slip_angle := 0.0
var drive_torque := 0.0
var brake_torque := 0.0
var applied_brake_torque := 0.0
var usage := 0.0
var tire_compression := 0.0
var surface_compression := 0.0
var suspension_force := 0.0
var antiroll_force_value := 0.0
var unsprung_compression := 0.0
var unsprung_speed := 0.0
var unsprung_acceleration := 0.0
var unsprung_initialized := false
var previous_base_velocity := Vector3.ZERO
var base_velocity_initialized := false
var unsprung_mass := 0.0
var unsprung_com_offset := Vector3.ZERO
var wheel_index := 0


func configure(mount: Vector3, setup: VehicleSetup, body: RigidBody3D, index: int) -> void:
	wheel_index = index
	var sphere := SphereShape3D.new()
	sphere.radius = setup.radius
	shape = sphere
	position = mount + Vector3.DOWN * (setup.rest - setup.bump)
	target_position = Vector3.DOWN * (setup.bump + setup.rebound)
	collision_mask = 1
	collide_with_areas = false
	max_results = 4
	add_exception(body)
	patch_query.exclude = [body.get_rid()]
	hub = position + target_position
	if setup.unsprung_masses.size() > 0 and setup.unsprung_com_offsets.size() > 0:
		unsprung_mass = setup.unsprung_masses[wheel_index]
		unsprung_com_offset = setup.unsprung_com_offsets[wheel_index]


func sample(state: PhysicsDirectBodyState3D, setup: VehicleSetup, index: int) -> void:
	if unsprung_mass > 0.0:
		_sample_unsprung(state, setup, index)
	else:
		_sample_ray_suspension(state, setup, index)


func _sample_ray_suspension(state: PhysicsDirectBodyState3D, setup: VehicleSetup, index: int) -> void:
	var was_grounded := grounded and cast_fraction > 0.0
	var previous_compression := compression
	var pose := state.transform
	var up := pose.basis.y
	var travel := target_position
	force_shapecast_update()
	var fraction := get_closest_collision_safe_fraction() if is_colliding() else 1.0
	var hit := _support_index(up)
	if fraction >= 1.0 or hit < 0:
		# A sweep can ignore shapes already touching its start. Probe that
		# pose explicitly before interpreting a miss as full droop.
		target_position = Vector3.ZERO
		force_shapecast_update()
		var overlap := _support_index(up)
		if overlap >= 0:
			hit = overlap
			fraction = 0.0
		elif hit >= 0:
			target_position = travel
			force_shapecast_update()
			hit = _support_index(up)
		target_position = travel

	cast_fraction = fraction if hit >= 0 else 1.0
	cast_pose_error = global_position.distance_to(pose * position)
	hub = position + travel * cast_fraction
	compression = setup.bump - (setup.bump + setup.rebound) * cast_fraction
	grounded = hit >= 0
	surface_body = null
	load = 0.0
	compression_speed = 0.0
	spring_force = 0.0
	damper_force = 0.0
	bump_force = 0.0
	projection = 0.0
	if not grounded:
		return

	normal = get_collision_normal(hit).normalized()
	contact = get_collision_point(hit)
	surface_body = get_collider(hit) as PhysicsBody3D
	_sample_surface()
	projection = normal.dot(up)
	var relative := point_velocity(state, contact) - ground_velocity
	var closing_speed := -relative.dot(normal)
	compression_speed = closing_speed / projection
	if cast_fraction == 0.0:
		# Travel is already at the hard stop. Penetration is not damper stroke.
		compression_speed = minf(compression_speed, 0.0)
	elif was_grounded:
		var sample_rate := (compression - previous_compression) / state.step
		# Retain smooth analytical rates within the cast's stroke resolution.
		# At an edge the endpoint normal can overstate the rate over a whole tick.
		var uncertainty := travel.length() / (128.0 * state.step)
		compression_speed = clampf(compression_speed, sample_rate - uncertainty, sample_rate + uncertainty)
	var axle := 0 if index < 2 else 1
	var damping := setup.compression[axle] if compression_speed >= 0.0 else setup.relaxation[axle]
	spring_force = setup.spring[axle] * maxf(compression, 0.0)
	bump_force = setup.bump_stop_rate * maxf(0.0, compression - setup.bump * 0.8)
	var speed_threshold := setup.fast_damping_threshold[axle]
	var fast_damping := setup.fast_compression[axle] if compression_speed >= 0.0 else setup.fast_relaxation[axle]
	var shaft_speed := absf(compression_speed)
	damper_force = damping * compression_speed
	if speed_threshold > 0.0 and shaft_speed > speed_threshold:
		damper_force = signf(compression_speed) * (
			damping * speed_threshold + fast_damping * (shaft_speed - speed_threshold)
		)
	if not was_grounded and damper_force > 0.0:
		# Limit the damper's first impulse to the available closing momentum.
		var arm := contact - pose.origin - state.center_of_mass
		var moment := arm.cross(normal)
		var inverse_mass := state.inverse_mass + moment.dot(state.inverse_inertia_tensor * moment)
		var axial_limit := maxf(closing_speed, 0.0) * projection / (4.0 * inverse_mass * state.step)
		damper_force = minf(damper_force, axial_limit)

	# Axial force does work over strut travel. Divide by the projection to
	# convert it to the equivalent contact-normal force at the tire patch.
	load = maxf(0.0, spring_force + bump_force + damper_force) / projection
	state.apply_force(normal * load, contact - pose.origin)


func _sample_unsprung(state: PhysicsDirectBodyState3D, setup: VehicleSetup, index: int) -> void:
	var up := state.transform.basis.y
	if not unsprung_initialized:
		_seed_unsprung(state, setup, index, up)
	unsprung_compression = setup.rest + hub.y - setup.mounts[index].y
	compression = unsprung_compression
	compression_speed = unsprung_speed
	var axle := 0 if index < 2 else 1
	spring_force = setup.spring[axle] * maxf(compression, 0.0)
	bump_force = setup.bump_stop_rate * maxf(0.0, compression - setup.bump * 0.8)
	var damping := setup.compression[axle] if compression_speed >= 0.0 else setup.relaxation[axle]
	damper_force = damping * compression_speed
	var threshold := setup.fast_damping_threshold[axle]
	var fast_damping := setup.fast_compression[axle] if compression_speed >= 0.0 else setup.fast_relaxation[axle]
	if threshold > 0.0 and absf(compression_speed) > threshold:
		damper_force = signf(compression_speed) * (
			damping * threshold + fast_damping * (absf(compression_speed) - threshold))
	suspension_force = spring_force + damper_force + bump_force
	_sample_patch(state, setup, up)


func _sample_patch(state: PhysicsDirectBodyState3D, setup: VehicleSetup, up: Vector3) -> void:
	patch_points.clear()
	patch_offsets.clear()
	patch_normals.clear()
	patch_velocities.clear()
	patch_grips.clear()
	patch_tire_ratios.clear()
	patch_normal_damping.clear()
	patch_surface_travels.clear()
	patch_bodies.clear()
	var hub_world := state.transform * hub
	var steered := state.transform.basis * Basis(Vector3.UP, angle)
	var patch_up := normal if grounded and normal.dot(up) > 0.7 else up
	var forward := (-steered.z).slide(patch_up).normalized()
	var right := forward.cross(patch_up)
	# Use the previous integrated load to size this tick's patch (A ≈ F/p).
	# A short initial patch lets an unloaded wheel establish contact on landing.
	patch_half_length = clampf(load / (setup.tire_patch_pressure * setup.tire_patch_width) * 0.5,
		0.012, sqrt(2.0 * setup.radius * setup.tire_radial_travel))
	var half_width := setup.tire_patch_width * 0.5
	var space := state.get_space_state()
	patch_query.collision_mask = collision_mask
	for longitudinal in PATCH_COORDS:
		for lateral in PATCH_COORDS:
			var offset: Vector3 = forward * (longitudinal * patch_half_length) + right * (lateral * half_width)
			var sample_center := hub_world + offset
			patch_query.from = sample_center + up * setup.radius
			patch_query.to = sample_center - up * (setup.radius + setup.tire_radial_travel) / 0.45
			var hit := space.intersect_ray(patch_query)
			if hit.is_empty() or (hit.normal as Vector3).dot(up) <= 0.45:
				continue
			var body := hit.collider as PhysicsBody3D
			patch_points.append(hit.position)
			patch_offsets.append(offset)
			patch_normals.append(hit.normal)
			patch_velocities.append(_surface_velocity(body, hit.position))
			patch_grips.append(maxf(float(body.get_meta("tire_grip", 1.0)), 0.0) if body != null else 1.0)
			patch_bodies.append(body)
			var surface_rate := float(body.get_meta(&"tire_surface_stiffness", 0.0)) if body != null else 0.0
			var surface_travel := float(body.get_meta(&"tire_surface_travel", 0.0)) if body != null else 0.0
			var tire_ratio := 1.0
			if surface_rate > 0.0 and surface_travel > 0.0:
				tire_ratio = surface_rate / (surface_rate + setup.tire_radial_stiffness)
			var surface_damping := maxf(float(body.get_meta(&"tire_surface_damping", 0.0)), 0.0) if body != null else 0.0
			# Each layer sees only its share of the motion. Match the
			# dissipation of the two dampers in that small-motion limit.
			var surface_ratio := 1.0 - tire_ratio
			patch_normal_damping.append(setup.tire_radial_damping * tire_ratio * tire_ratio
				+ surface_damping * surface_ratio * surface_ratio)
			patch_tire_ratios.append(tire_ratio)
			patch_surface_travels.append(surface_travel)



func _seed_unsprung(state: PhysicsDirectBodyState3D, setup: VehicleSetup, index: int, up: Vector3) -> void:
	# Start from the old spring rest pose and project once to the nearby road.
	var start := setup.mounts[index] + Vector3.DOWN * (setup.rest - setup.bump)
	position = start
	target_position = Vector3.DOWN * (setup.bump + setup.rebound)
	force_shapecast_update()
	var hit := _support_index(up)
	var fraction := get_closest_collision_safe_fraction() if hit >= 0 else 1.0
	if hit >= 0 and fraction < 1.0:
		hub = start + target_position * fraction
	else:
		hub = setup.mounts[index] + Vector3.DOWN * setup.rest
	unsprung_compression = setup.rest + hub.y - setup.mounts[index].y
	unsprung_compression = clampf(unsprung_compression, -setup.rebound, setup.bump)
	hub.y = setup.mounts[index].y - setup.rest + unsprung_compression
	unsprung_speed = 0.0
	unsprung_initialized = true
	var mass_point := state.transform * (setup.mounts[index] + Vector3.DOWN * setup.rest + unsprung_com_offset)
	previous_base_velocity = point_velocity(state, mass_point)
	base_velocity_initialized = true


func integrate_unsprung(state: PhysicsDirectBodyState3D, setup: VehicleSetup,
		antiroll_force: float = 0.0) -> void:
	antiroll_force_value = antiroll_force
	if unsprung_mass <= 0.0 or not unsprung_initialized:
		return
	var dt := state.step
	var substeps := clampi(ceili(dt * 240.0), 1, 8)
	var sub_dt := dt / float(substeps)
	var up := state.transform.basis.y
	var base_local := setup.mounts[wheel_index] + Vector3.DOWN * setup.rest + unsprung_com_offset
	var base_world := state.transform * base_local
	var base_velocity := point_velocity(state, base_world)
	var base_acceleration := Vector3.ZERO
	if base_velocity_initialized:
		base_acceleration = (base_velocity - previous_base_velocity) / dt
	previous_base_velocity = base_velocity
	base_velocity_initialized = true
	var total_spring := 0.0
	var total_damper := 0.0
	var total_bump := 0.0
	var total_load := 0.0
	var total_tire_compression := 0.0
	var total_surface_compression := 0.0
	var weighted_contact := Vector3.ZERO
	var weighted_velocity := Vector3.ZERO
	var weighted_grip := 0.0
	patch_sample_loads.resize(patch_points.size())
	patch_sample_loads.fill(0.0)
	support_force = Vector3.ZERO
	for substep in substeps:
		var axle := 0 if wheel_index < 2 else 1
		var spring := setup.spring[axle] * maxf(unsprung_compression, 0.0)
		var bump_stop := setup.bump_stop_rate * maxf(0.0, unsprung_compression - setup.bump * 0.8)
		var damping := setup.compression[axle] if unsprung_speed >= 0.0 else setup.relaxation[axle]
		var damper := damping * unsprung_speed
		var threshold := setup.fast_damping_threshold[axle]
		var fast_damping := setup.fast_compression[axle] if unsprung_speed >= 0.0 else setup.fast_relaxation[axle]
		if threshold > 0.0 and absf(unsprung_speed) > threshold:
			damper = signf(unsprung_speed) * (
				damping * threshold + fast_damping * (absf(unsprung_speed) - threshold))
		var local_hub := hub
		local_hub.y = setup.mounts[wheel_index].y - setup.rest + unsprung_compression
		var hub_world := state.transform * local_hub
		var mass_point := state.transform * (local_hub + unsprung_com_offset)
		var hub_velocity := point_velocity(state, mass_point) + up * unsprung_speed
		var tire_force := Vector3.ZERO
		for i in patch_points.size():
			var sample_normal := patch_normals[i]
			var clearance := (hub_world + patch_offsets[i] - patch_points[i]).dot(sample_normal) - setup.radius
			if clearance >= 0.0:
				continue
			# Two springs in series split the overlap. Once the gravel bottoms,
			# any additional overlap goes into the tire.
			var tire_ratio := patch_tire_ratios[i]
			var sink := minf(-clearance * (1.0 - tire_ratio), patch_surface_travels[i])
			var deflection := minf(-clearance - sink, setup.tire_radial_travel)
			var closing_speed := -(hub_velocity - patch_velocities[i]).dot(sample_normal)
			var local_load := maxf(0.0, setup.tire_radial_stiffness * deflection
				+ patch_normal_damping[i] * closing_speed) * PATCH_WEIGHT
			tire_force += sample_normal * local_load
			var average_load := local_load / substeps
			patch_sample_loads[i] += average_load
			total_load += average_load
			weighted_contact += (patch_points[i] - sample_normal * sink - base_world) * average_load
			weighted_velocity += patch_velocities[i] * average_load
			weighted_grip += patch_grips[i] * average_load
			total_tire_compression += deflection * PATCH_WEIGHT / substeps
			total_surface_compression += sink * PATCH_WEIGHT / substeps
		total_spring += spring / float(substeps)
		total_damper += damper / float(substeps)
		total_bump += bump_stop / float(substeps)
		support_force += tire_force / substeps
		var suspension_force_on_mass := -up * (spring + damper + bump_stop)
		var total_force := (tire_force + suspension_force_on_mass
			+ up * antiroll_force + state.total_gravity * unsprung_mass)
		var angular_up_speed := state.angular_velocity.cross(up).length_squared()
		unsprung_acceleration = total_force.dot(up) / unsprung_mass - base_acceleration.dot(up)
		unsprung_acceleration += angular_up_speed * unsprung_compression
		unsprung_speed += unsprung_acceleration * sub_dt
		unsprung_compression += unsprung_speed * sub_dt
		if unsprung_compression > setup.bump:
			unsprung_compression = setup.bump
			unsprung_speed = minf(unsprung_speed, 0.0)
		elif unsprung_compression < -setup.rebound:
			unsprung_compression = -setup.rebound
			unsprung_speed = maxf(unsprung_speed, 0.0)
	spring_force = total_spring
	damper_force = total_damper
	bump_force = total_bump
	suspension_force = spring_force + damper_force + bump_force
	load = total_load
	tire_compression = total_tire_compression
	surface_compression = total_surface_compression
	grounded = load > 0.0
	surface_body = null
	if grounded:
		contact = base_world + weighted_contact / load
		normal = support_force.normalized()
		ground_velocity = weighted_velocity / load
		grip = weighted_grip / load
		var dominant_sample := 0
		for i in range(1, patch_sample_loads.size()):
			if patch_sample_loads[i] > patch_sample_loads[dominant_sample]:
				dominant_sample = i
		surface_body = patch_bodies[dominant_sample]
	compression = unsprung_compression
	compression_speed = unsprung_speed
	hub.y = setup.mounts[wheel_index].y - setup.rest + unsprung_compression
	position.y = hub.y


## Restores recorded suspension travel. The previous load sizes the first contact patch.
func restore_suspension(setup: VehicleSetup, travel: float, travel_speed: float, previous_load: float) -> void:
	reset_unsprung()
	load = previous_load
	if unsprung_mass <= 0.0:
		return
	unsprung_compression = clampf(travel, -setup.rebound, setup.bump)
	unsprung_speed = travel_speed
	hub.y = setup.mounts[wheel_index].y - setup.rest + unsprung_compression
	position.y = hub.y
	unsprung_initialized = true


func reset_unsprung() -> void:
	unsprung_initialized = false
	grounded = false
	load = 0.0
	support_force = Vector3.ZERO
	surface_compression = 0.0
	base_velocity_initialized = false
	unsprung_compression = 0.0
	unsprung_speed = 0.0
	unsprung_acceleration = 0.0
	antiroll_force_value = 0.0




func _support_index(up: Vector3) -> int:
	var best := -1
	var best_projection := 0.45
	for i in get_collision_count():
		var candidate := get_collision_normal(i).normalized().dot(up)
		if candidate > best_projection:
			best = i
			best_projection = candidate
	return best


func _sample_surface() -> void:
	ground_velocity = Vector3.ZERO
	grip = 1.0
	if surface_body == null:
		return
	grip = maxf(float(surface_body.get_meta("tire_grip", 1.0)), 0.0)
	ground_velocity = _surface_velocity(surface_body, contact)


static func _surface_velocity(body: PhysicsBody3D, point: Vector3) -> Vector3:
	if body is RigidBody3D:
		var surface_com := body.to_global(body.center_of_mass)
		return body.linear_velocity + body.angular_velocity.cross(point - surface_com)
	if body is StaticBody3D:
		return body.constant_linear_velocity + body.constant_angular_velocity.cross(point - body.global_position)
	return Vector3.ZERO


static func point_velocity(state: PhysicsDirectBodyState3D, point: Vector3) -> Vector3:
	var arm := point - state.transform.origin - state.center_of_mass
	return state.linear_velocity + state.angular_velocity.cross(arm)
