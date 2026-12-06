class_name DynamicsBody
extends RigidBody3D

@export var setup: VehicleSetup
@onready var wheels: Array[DynamicsWheel] = [$FrontLeft, $FrontRight, $RearLeft, $RearRight]
const ReducedCorner = preload("res://Scripts/Vehicles/Dynamics/ReducedSuspensionCorner.gd")
var reduced_corners: Array[ReducedCorner] = []

const Aero = preload("res://Scripts/Vehicles/Dynamics/Aerodynamics.gd")
const Brake = preload("res://Scripts/Vehicles/Dynamics/Brake.gd")

var controls := preload("res://Scripts/Vehicles/Dynamics/VehicleController.gd").new()
var engine := preload("res://Scripts/Vehicles/Dynamics/Engine.gd").new()
var clutch := preload("res://Scripts/Vehicles/Dynamics/Clutch.gd").new()
var transmission := preload("res://Scripts/Vehicles/Dynamics/Transmission.gd").new()
var differential := preload("res://Scripts/Vehicles/Dynamics/Differential.gd").new()
var steering := preload("res://Scripts/Vehicles/Dynamics/Steering.gd").new()
var dynamics_enabled := true
var capture_chassis_contacts := false
var strongest_chassis_contact := ""
var strongest_chassis_impulse := 0.0
var aerodynamics_enabled := true
var unsprung_dynamics_enabled := false
var sprung_mass_value := 0.0
var wind := Vector3.ZERO
var step_usec := 0.0
var acceleration_local := Vector3.ZERO
var previous_velocity := Vector3.ZERO
var reset_requested := false
var reset_transform := Transform3D.IDENTITY


func _ready() -> void:
	unsprung_dynamics_enabled = (setup.sprung_mass > 0.0 and setup.unsprung_masses.size() == wheels.size()
		and setup.unsprung_com_offsets.size() == wheels.size())
	sprung_mass_value = setup.sprung_mass if unsprung_dynamics_enabled else setup.mass
	mass = sprung_mass_value
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = setup.sprung_center_of_mass if unsprung_dynamics_enabled else setup.center_of_mass
	inertia = setup.sprung_inertia if unsprung_dynamics_enabled else setup.inertia
	differential.configure(setup)
	for i in wheels.size():
		wheels[i].configure(setup.mounts[i], setup, self, i)


## Puts the car into a recorded mid-drive state. Call between physics ticks.
## `wheel_states` holds per-wheel [omega, compression, compression_speed, load].
func restore_state(pose: Transform3D, linear: Vector3, angular: Vector3, wheel_states: Array) -> void:
	global_transform = pose
	linear_velocity = linear
	angular_velocity = angular
	previous_velocity = linear
	for corner in reduced_corners:
		corner.reset()
	for i in wheels.size():
		var values: Array = wheel_states[i]
		wheels[i].omega = values[0]
		wheels[i].restore_suspension(setup, values[1], values[2], values[3])


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if reset_requested:
		reset_requested = false
		state.transform = reset_transform
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		previous_velocity = Vector3.ZERO
		for corner in reduced_corners:
			corner.reset()
		for wheel in wheels:
			wheel.omega = 0.0
			wheel.reset_unsprung()
		return
	if not dynamics_enabled:
		return
	if capture_chassis_contacts:
		strongest_chassis_contact = ""
		strongest_chassis_impulse = 0.0
		for i in state.get_contact_count():
			var impulse := state.get_contact_impulse(i).length()
			if strongest_chassis_contact.is_empty() or impulse > strongest_chassis_impulse:
				var shape_owner := shape_find_owner(state.get_contact_local_shape(i))
				var shape_node := shape_owner_get_owner(shape_owner) as Node
				strongest_chassis_contact = String(shape_node.name) if shape_node != null else "unknown"
				strongest_chassis_impulse = impulse
	var start := Time.get_ticks_usec()
	acceleration_local = state.transform.basis.inverse() * (state.linear_velocity - previous_velocity) / state.step
	previous_velocity = state.linear_velocity
	steering.step(controls.steering, setup, wheels, state.step,
		controls.input_device == DynamicsController.InputDevice.STEERING_WHEEL)
	if not reduced_corners.is_empty():
		var rack_travel := (reduced_corners[0].rack_travel_for(wheels[0].angle)
			+ reduced_corners[1].rack_travel_for(wheels[1].angle)) * 0.5
		for corner in reduced_corners:
			if unsprung_dynamics_enabled and wheels[corner.index].unsprung_initialized:
				corner.solve_hub_height(wheels[corner.index].hub.y, rack_travel if corner.index < 2 else 0.0)
				wheels[corner.index].sample(state, setup, corner.index)
			else:
				corner.sample(state, rack_travel if corner.index < 2 else 0.0)
	else:
		for i in wheels.size():
			wheels[i].sample(state, setup, i)
	if unsprung_dynamics_enabled:
		var antiroll_forces := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
		for axle in 2:
			var left := axle * 2
			var right := left + 1
			var bar_force := -setup.anti_roll_bar[axle] * (
				wheels[left].unsprung_compression - wheels[right].unsprung_compression)
			antiroll_forces[left] = bar_force
			antiroll_forces[right] = -bar_force
		for i in wheels.size():
			wheels[i].integrate_unsprung(state, setup, antiroll_forces[i])
		if not reduced_corners.is_empty():
			for corner in reduced_corners:
				var rack_x := (reduced_corners[0].rack_position.x - reduced_corners[0].steering_inner.x
					+ reduced_corners[1].rack_position.x - reduced_corners[1].steering_inner.x) * 0.5
				corner.solve_hub_height(wheels[corner.index].hub.y, rack_x if corner.index < 2 else 0.0)
		for i in wheels.size():
			# Equivalent wheel rate includes both the arm and the strut reactions.
			var local_point := wheels[i].hub
			var spring_reaction := state.transform.basis.y * (
				wheels[i].suspension_force - antiroll_forces[i])
			state.apply_force(spring_reaction, state.transform.basis * local_point)
			# The slider integrates only the axial component of ground support.
			# Its guides transmit the perpendicular component to the chassis.
			if wheels[i].grounded:
				var guide_force := wheels[i].support_force.slide(state.transform.basis.y)
				state.apply_force(guide_force, state.transform.basis * local_point)
	var ratio: float = transmission.ratio(setup)
	differential.sample(wheels)
	var shaft_speed: float = differential.speed * ratio
	var free_speed: float = engine.free_speed(setup, controls.throttle, state.step)
	var engagement: float = controls.engagement(setup, engine.omega, shaft_speed, state.step) if ratio != 0.0 else 0.0
	var transfer: float = clutch.solve(free_speed, shaft_speed,
		differential.inverse_inertia * ratio * ratio, setup, engagement, state.step)
	engine.accept_speed(free_speed - transfer * state.step / setup.engine_inertia, setup)
	differential.distribute(transfer * ratio, wheels)
	Brake.apply(maxf(controls.brake, float(controls.parked)), controls.parking, setup, wheels)
	for i in wheels.size():
		DynamicsTire.step(wheels[i], state, setup, i)
	if aerodynamics_enabled:
		Aero.apply(state, setup, wind)
	step_usec = float(Time.get_ticks_usec() - start)
