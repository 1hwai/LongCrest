class_name DynamicsClutch
extends RefCounted

var torque := 0.0
var slip := 0.0


func solve(engine_speed: float, input_speed: float, input_inverse_inertia: float,
		setup: VehicleSetup, engagement: float, delta: float) -> float:
	slip = engine_speed - input_speed
	var viscosity := setup.clutch_viscosity * engagement
	var cap := setup.clutch_capacity * engagement
	var combined_inverse_inertia := 1.0 / setup.engine_inertia + input_inverse_inertia
	torque = clampf(viscosity * slip / (1.0 + viscosity * delta * combined_inverse_inertia), -cap, cap)
	return torque
