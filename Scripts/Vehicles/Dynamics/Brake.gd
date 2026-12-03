class_name DynamicsBrake
extends RefCounted


static func apply(service: float, parking: bool, setup: VehicleSetup, wheels: Array[DynamicsWheel]) -> void:
	for i in wheels.size():
		var share := setup.front_brake_share if i < 2 else 1.0 - setup.front_brake_share
		var torque := 2.0 * setup.brake_torque * share * clampf(service, 0.0, 1.0)
		if parking and i >= 2:
			torque = maxf(torque, setup.brake_torque)
		wheels[i].brake_torque = torque
