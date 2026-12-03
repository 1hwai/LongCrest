class_name DynamicsAerodynamics
extends RefCounted


static func pressure(relative_air: Vector3, density: float) -> float:
	return 0.5 * density * relative_air.length_squared()


static func apply(state: PhysicsDirectBodyState3D, setup: VehicleSetup, wind: Vector3) -> void:
	var basis := state.transform.basis
	var relative := state.linear_velocity - wind
	var q := pressure(relative, setup.air_density)
	if q <= 0.0:
		return
	state.apply_force(-relative.normalized() * q * setup.drag_area, basis * setup.drag_center)
	state.apply_force(-basis.y * q * setup.downforce_area.x, basis * setup.front_aero_center)
	state.apply_force(-basis.y * q * setup.downforce_area.y, basis * setup.rear_aero_center)
