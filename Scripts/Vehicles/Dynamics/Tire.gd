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
		var curve := TireCurve.new(setup, wheel)
		var peak := curve.peak_force * dt
		var arm := wheel.contact - state.transform.origin - state.center_of_mass
		var compliance := Vector2(_inverse_mass(state, setup, arm, forward), _inverse_mass(state, setup, arm, right))
		var reference := maxf(absf(speed.x), absf(rim_speed))
		var blend := smoothstep(0.35, 2.0, maxf(reference, absf(speed.y)))
		# At a crawl, use a bounded velocity constraint. At speed, recover the
		# slope of the slip curve. The implicit denominator includes wheel inertia.
		var softness := reference * blend
		var x_inverse_mass := compliance.x + softness / (curve.longitudinal_stiffness * dt)
		var lateral_reference := maxf(absf(speed.x), absf(speed.y))
		var y_inverse_mass := compliance.y + lateral_reference * blend / (curve.lateral_stiffness * dt)
		# The linear solve follows the curve's initial slope; the curve caps it
		# past the linear range. Near standstill keep the static peak.
		var cap := peak * lerpf(1.0, curve.factor(wheel.slip, tan(wheel.slip_angle)), blend)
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
		wheel.usage = impulse.length() / peak if peak > 0.0 else 0.0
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


## Magic Formula curve for one contact. The shape factors follow Pacejka's
## parameter determination from peak slip, sliding ratio and initial slope
## (Tyre and Vehicle Dynamics, 3rd ed., sec. 4.3.2). Combined slip uses the
## slip normalised by the peak slip in each direction.
class TireCurve:
	var peak_force := 0.0
	var longitudinal_stiffness := 1.0
	var lateral_stiffness := 1.0
	var peak_slip_ratio := 1.0
	var peak_slip_tangent := 1.0
	var sliding := 1.0

	func _init(setup: VehicleSetup, wheel: DynamicsWheel) -> void:
		var reference := setup.tire_reference_load if setup.tire_reference_load > 0.0 else setup.mass * 9.80665 * 0.25
		var load := wheel.load
		var scale := 1.0
		sliding = setup.tire_sliding_ratio
		if wheel.surface_body != null:
			scale = maxf(float(wheel.surface_body.get_meta(&"tire_slip_scale", 1.0)), 0.05)
			sliding = clampf(float(wheel.surface_body.get_meta(&"tire_sliding_ratio", sliding)), 0.3, 1.0)
		var load_change := (load - reference) / reference
		var friction := setup.friction * wheel.grip * maxf(0.2, 1.0 + setup.tire_load_sensitivity * load_change)
		peak_force = friction * load
		# Magic Formula cornering stiffness load dependence (pKy2 = 2).
		var stiffness_load := sin(2.0 * atan(load / (2.0 * reference))) / sin(2.0 * atan(0.5))
		# A surface stretches the curve: peak force by its grip, peak slip by
		# its slip scale, so the initial slope scales by grip / slip scale.
		var surface := wheel.grip / scale
		longitudinal_stiffness = maxf(setup.longitudinal_stiffness * stiffness_load * surface, 1.0)
		lateral_stiffness = maxf(setup.lateral_stiffness * stiffness_load * surface, 1.0)
		peak_slip_ratio = setup.tire_peak_slip_ratio * scale
		peak_slip_tangent = tan(setup.tire_peak_slip_angle) * scale

	## Available force over peak force at a combined slip state.
	func factor(slip_ratio: float, slip_tangent: float) -> float:
		if peak_force <= 0.0:
			return 1.0
		var nx := slip_ratio / peak_slip_ratio
		var ny := slip_tangent / peak_slip_tangent
		var sigma := sqrt(nx * nx + ny * ny)
		if sigma < 1e-6:
			return 1.0
		# Initial slope of the normalised curve along this slip direction.
		var slope := (nx * nx * longitudinal_stiffness * peak_slip_ratio
			+ ny * ny * lateral_stiffness * peak_slip_tangent) / (sigma * sigma * peak_force)
		var c := 2.0 - 2.0 / PI * asin(sliding)
		var b := maxf(slope / c, 1e-3)
		var e := minf((b - tan(PI / (2.0 * c))) / (b - atan(b)), 0.99)
		var x := b * sigma
		return sin(c * atan(x - e * (x - atan(x))))


static func _inverse_mass(state: PhysicsDirectBodyState3D, setup: VehicleSetup, arm: Vector3, axis: Vector3) -> float:
	var moment := arm.cross(axis)
	# Four contacts solve against the same pre-step chassis velocity.
	var inverse_mass := 1.0 / setup.mass if setup.sprung_mass > 0.0 else state.inverse_mass
	return 4.0 * (inverse_mass + moment.dot(state.inverse_inertia_tensor * moment))
