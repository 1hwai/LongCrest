class_name DynamicsBody
extends RigidBody3D

@export var setup: VehicleSetup
@onready var wheels: Array[DynamicsWheel] = [$FrontLeft, $FrontRight, $RearLeft, $RearRight]
const Aero = preload("res://Scripts/Vehicles/Dynamics/Aerodynamics.gd")
const Brake = preload("res://Scripts/Vehicles/Dynamics/Brake.gd")

var controls := preload("res://Scripts/Vehicles/Dynamics/VehicleController.gd").new()
var engine := preload("res://Scripts/Vehicles/Dynamics/Engine.gd").new()
var clutch := preload("res://Scripts/Vehicles/Dynamics/Clutch.gd").new()
var transmission := preload("res://Scripts/Vehicles/Dynamics/Transmission.gd").new()
var differential := preload("res://Scripts/Vehicles/Dynamics/Differential.gd").new()
var steering := preload("res://Scripts/Vehicles/Dynamics/Steering.gd").new()
var dynamics_enabled := true
var aerodynamics_enabled := true
var wind := Vector3.ZERO
var step_usec := 0.0
var acceleration_local := Vector3.ZERO
var previous_velocity := Vector3.ZERO
var reset_requested := false
var reset_transform := Transform3D.IDENTITY


func _ready() -> void:
	mass = setup.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = setup.center_of_mass
	inertia = setup.inertia
	differential.configure(setup)
	for i in wheels.size():
		wheels[i].configure(setup.mounts[i], setup, self)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if reset_requested:
		reset_requested = false
		state.transform = reset_transform
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		previous_velocity = Vector3.ZERO
		for wheel in wheels:
			wheel.omega = 0.0
		return
	if not dynamics_enabled:
		return
	var start := Time.get_ticks_usec()
	acceleration_local = state.transform.basis.inverse() * (state.linear_velocity - previous_velocity) / state.step
	previous_velocity = state.linear_velocity
	for i in wheels.size():
		wheels[i].sample(state, setup, i)
	steering.step(controls.steering, setup, wheels, state.step)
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
