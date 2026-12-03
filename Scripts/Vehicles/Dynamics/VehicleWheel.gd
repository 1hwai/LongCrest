class_name DynamicsWheel
extends ShapeCast3D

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


func configure(mount: Vector3, setup: VehicleSetup, body: RigidBody3D) -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = setup.radius
	shape = sphere
	position = mount + Vector3.DOWN * (setup.rest - setup.bump)
	target_position = Vector3.DOWN * (setup.bump + setup.rebound)
	collision_mask = 1
	collide_with_areas = false
	max_results = 4
	add_exception(body)
	hub = position + target_position


func sample(state: PhysicsDirectBodyState3D, setup: VehicleSetup, index: int) -> void:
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
	damper_force = damping * compression_speed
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
	if surface_body is RigidBody3D:
		var surface_com := surface_body.to_global(surface_body.center_of_mass)
		ground_velocity = surface_body.linear_velocity + surface_body.angular_velocity.cross(contact - surface_com)
	elif surface_body is StaticBody3D:
		ground_velocity = surface_body.constant_linear_velocity
		ground_velocity += surface_body.constant_angular_velocity.cross(contact - surface_body.global_position)


static func point_velocity(state: PhysicsDirectBodyState3D, point: Vector3) -> Vector3:
	var arm := point - state.transform.origin - state.center_of_mass
	return state.linear_velocity + state.angular_velocity.cross(arm)
