class_name DynamicsController
extends RefCounted

enum InputDevice { KEYBOARD, GAMEPAD, STEERING_WHEEL }

var throttle := 0.0
var steering := 0.0
var brake := 0.0
var parking := false
var parked := true
var automatic_clutch := true
var clutch_pedal := 0.0
var shift_remaining := 0.0
var input_device := InputDevice.KEYBOARD


func read_actions() -> void:
	throttle = Input.get_action_strength("vehicle_throttle")
	steering = Input.get_axis("vehicle_right", "vehicle_left")
	brake = Input.get_action_strength("vehicle_brake")
	parking = Input.is_action_pressed("vehicle_parking_brake")
	clutch_pedal = Input.get_action_strength("vehicle_clutch")


func engagement(setup: VehicleSetup, omega: float, shaft_speed: float, delta: float) -> float:
	shift_remaining = maxf(0.0, shift_remaining - delta)
	var shift_factor := 1.0 - smoothstep(0.0, 0.20, shift_remaining)
	if not automatic_clutch:
		return (1.0 - clutch_pedal) * shift_factor
	var rolling := smoothstep(0.40, 1.00, shaft_speed / setup.idle_speed)
	var launching := throttle * smoothstep(0.95, 1.85, omega / setup.idle_speed) * 0.65
	return maxf(rolling, launching) * shift_factor * (1.0 - clutch_pedal)
