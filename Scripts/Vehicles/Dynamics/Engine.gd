class_name DynamicsEngine
extends RefCounted

var omega := 0.0
var torque := 0.0
var running := false
var starting := false


func toggle() -> void:
	if running or starting:
		running = false
		starting = false
	else:
		starting = true


func free_speed(setup: VehicleSetup, throttle: float, delta: float) -> float:
	if starting and omega >= setup.stall_speed * 1.15:
		starting = false
		running = true
	var friction := 0.0
	if omega > 0.0:
		friction = 12.0 + 0.045 * omega
	torque = 115.0 if starting else 0.0
	if running:
		var limiter := 1.0 - smoothstep(setup.limit_speed * 0.96, setup.limit_speed, omega)
		var idle_control := clampf((setup.idle_speed - omega) * 9.0, 0.0, 95.0)
		torque = (_available(setup.torque_curve) * throttle + idle_control) * limiter
	return maxf(0.0, omega + (torque - friction) * delta / setup.engine_inertia)


func accept_speed(speed: float, setup: VehicleSetup) -> void:
	omega = maxf(0.0, speed)
	if running and omega < setup.stall_speed:
		running = false


func _available(curve: PackedVector2Array) -> float:
	for i in range(1, curve.size()):
		if omega <= curve[i].x:
			return lerpf(curve[i - 1].y, curve[i].y, inverse_lerp(curve[i - 1].x, curve[i].x, omega))
	return curve[-1].y if not curve.is_empty() else 0.0
