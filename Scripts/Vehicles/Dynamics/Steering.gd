class_name DynamicsSteering
extends RefCounted

var angle := 0.0


func step(input: float, setup: VehicleSetup, wheels: Array[DynamicsWheel], delta: float) -> void:
	var front := (setup.mounts[0] + setup.mounts[1]) * 0.5
	var rear := (setup.mounts[2] + setup.mounts[3]) * 0.5
	var wheelbase := absf(front.z - rear.z)
	var half_track := absf(setup.mounts[1].x - setup.mounts[0].x) * 0.5
	var limit := atan(wheelbase / (wheelbase / tan(setup.steering_limit) + half_track))
	angle = move_toward(angle, limit * clampf(input, -1.0, 1.0), setup.steering_rate * delta)
	var tangent := tan(angle)
	for i in 2:
		wheels[i].angle = atan2(wheelbase * tangent, wheelbase + (setup.mounts[i].x - front.x) * tangent)
