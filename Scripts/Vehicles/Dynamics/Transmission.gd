class_name DynamicsTransmission
extends RefCounted

var gear := 1


func ratio(setup: VehicleSetup) -> float:
	if gear < 0:
		return -setup.reverse * setup.final_drive
	if gear == 0:
		return 0.0
	return setup.gears[gear - 1] * setup.final_drive
