class_name DynamicsSteering
extends RefCounted

var angle := 0.0


## Centre-line road wheel angle at which the inner wheel reaches the limit.
static func lock_angle(setup: VehicleSetup) -> float:
	var wheelbase := absf((setup.mounts[0].z + setup.mounts[1].z - setup.mounts[2].z - setup.mounts[3].z) * 0.5)
	var half_track := absf(setup.mounts[1].x - setup.mounts[0].x) * 0.5
	return atan(wheelbase / (wheelbase / tan(setup.steering_limit) + half_track))


## A direct input is a handwheel position; others approach the target at
## `steering_rate` because keys and sticks have no physical wheel angle.
func step(input: float, setup: VehicleSetup, wheels: Array[DynamicsWheel], delta: float, direct := false) -> void:
	var front := (setup.mounts[0] + setup.mounts[1]) * 0.5
	var rear := (setup.mounts[2] + setup.mounts[3]) * 0.5
	var wheelbase := absf(front.z - rear.z)
	var target := lock_angle(setup) * clampf(input, -1.0, 1.0)
	angle = target if direct else move_toward(angle, target, setup.steering_rate * delta)
	var tangent := tan(angle)
	for i in 2:
		wheels[i].angle = atan2(wheelbase * tangent, wheelbase + (setup.mounts[i].x - front.x) * tangent)
