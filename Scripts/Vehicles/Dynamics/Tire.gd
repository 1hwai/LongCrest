class_name DynamicsTire
extends RefCounted

const SLIP_EPSILON := 0.05


static func step(wheel: DynamicsWheel, state: PhysicsDirectBodyState3D, setup: VehicleSetup, index: int) -> void:
	var dt := state.step
	var radius := setup.radius
	var inertia := float(setup.wheel_inertia[index])
	var free_omega := wheel.omega + wheel.drive_torque * dt / inertia
	var brake_step := wheel.brake_torque * dt / inertia
	wheel.fx = 0.0
	wheel.fy = 0.0
	wheel.slip = 0.0
	wheel.slip_angle = 0.0
	wheel.usage = 0.0

	if wheel.grounded and wheel.load > 0.0:
		var steered := state.transform.basis * Basis(Vector3.UP, wheel.angle)
		var forward := (-steered.z).slide(wheel.normal).normalized()
		var right := forward.cross(wheel.normal).normalized()
		var relative := DynamicsWheel.point_velocity(state, wheel.contact) - wheel.ground_velocity
		var speed := Vector2(relative.dot(forward), relative.dot(right))
		var rim_speed := radius * wheel.omega
		wheel.slip = (rim_speed - speed.x) / maxf(SLIP_EPSILON, maxf(absf(speed.x), absf(rim_speed)))
		wheel.slip_angle = atan2(speed.y, maxf(absf(speed.x), SLIP_EPSILON))

		var rolling_step := setup.rolling_resistance * wheel.load * radius * dt / inertia
		free_omega = move_toward(free_omega, 0.0, rolling_step)
		var cap := setup.friction * wheel.grip * wheel.load * dt
		var arm := wheel.contact - state.transform.origin - state.center_of_mass
		var compliance := Vector2(_inverse_mass(state, setup, arm, forward), _inverse_mass(state, setup, arm, right))
		var reference := maxf(absf(speed.x), absf(rim_speed))
		var blend := smoothstep(0.35, 2.0, maxf(reference, absf(speed.y)))
		# At a crawl, use a bounded velocity constraint. At speed, recover the
		# slope of the slip curve. The implicit denominator includes wheel inertia.
		var softness := reference * blend
		var x_inverse_mass := compliance.x + softness / (setup.longitudinal_stiffness * dt)
		var lateral_reference := maxf(absf(speed.x), absf(speed.y))
		var y_inverse_mass := compliance.y + lateral_reference * blend / (setup.lateral_stiffness * dt)
		var gravity := state.total_gravity * dt
		speed += Vector2(gravity.dot(forward), gravity.dot(right))
		var lateral := -speed.y / y_inverse_mass
		var locked := Vector2(-speed.x / x_inverse_mass, lateral).limit_length(cap)
		var lock_brake := free_omega - locked.x * radius / inertia
		var impulse: Vector2
		if brake_step > 0.0 and absf(lock_brake) <= brake_step:
			impulse = locked
			wheel.omega = 0.0
			wheel.applied_brake_torque = absf(lock_brake) * inertia / dt
		else:
			var braked_omega := free_omega - signf(lock_brake) * brake_step
			var longitudinal := (braked_omega * radius - speed.x) / (x_inverse_mass + radius * radius / inertia)
			impulse = Vector2(longitudinal, lateral).limit_length(cap)
			wheel.omega = braked_omega - impulse.x * radius / inertia
			wheel.applied_brake_torque = wheel.brake_torque
		wheel.fx = impulse.x / dt
		wheel.fy = impulse.y / dt
		wheel.usage = impulse.length() / cap if cap > 0.0 else 0.0
		var tire_force := forward * wheel.fx + right * wheel.fy
		var force_scale := setup.sprung_mass / setup.mass if setup.sprung_mass > 0.0 else 1.0
		var body_offset := wheel.contact - state.transform.origin
		# Keep chassis translation consistent with the full vehicle mass while
		# retaining the full contact moment against the full-assembly inertia.
		state.apply_force(tire_force * force_scale, body_offset)
		if force_scale < 1.0:
			var torque_arm := body_offset - state.center_of_mass
			state.apply_torque(torque_arm.cross(tire_force * (1.0 - force_scale)))
	else:
		wheel.omega = move_toward(free_omega, 0.0, brake_step)
		wheel.applied_brake_torque = absf(free_omega - wheel.omega) * inertia / dt
	wheel.spin = wrapf(wheel.spin + wheel.omega * dt, -PI, PI)


static func _inverse_mass(state: PhysicsDirectBodyState3D, setup: VehicleSetup, arm: Vector3, axis: Vector3) -> float:
	var moment := arm.cross(axis)
	# Four contacts solve against the same pre-step chassis velocity.
	var inverse_mass := 1.0 / setup.mass if setup.sprung_mass > 0.0 else state.inverse_mass
	return 4.0 * (inverse_mass + moment.dot(state.inverse_inertia_tensor * moment))
