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
## Handwheel rotation past the rack lock, positive to the left (rad).
var handwheel_excess := 0.0


## Reads the DriveInput autoload. A wheel either turns the handwheel 1:1
## ("realistic") or spans the full rack lock over its rotation ("full").
func read_actions(input: Node, setup: VehicleSetup) -> void:
	input_device = input.source
	handwheel_excess = 0.0
	if input_device == InputDevice.STEERING_WHEEL and input.has_wheel():
		var position: float = input.steering_position()
		if input.settings.steering_mode == "full":
			steering = clampf(position, -1.0, 1.0)
		else:
			apply_wheel(position * deg_to_rad(float(input.settings.wheel_rotation)) * 0.5, setup)
	else:
		steering = input.strength("steer_left") - input.strength("steer_right")
	throttle = input.strength("throttle")
	brake = input.strength("brake")
	clutch_pedal = input.strength("clutch")
	parking = input.is_pressed("handbrake")


## Converts a handwheel angle to the steering command through the fixed ratio.
func apply_wheel(handwheel: float, setup: VehicleSetup) -> void:
	var lock := DynamicsSteering.lock_angle(setup) * setup.steering_ratio
	steering = clampf(handwheel / lock, -1.0, 1.0)
	handwheel_excess = handwheel - steering * lock


func engagement(setup: VehicleSetup, omega: float, shaft_speed: float, delta: float) -> float:
	shift_remaining = maxf(0.0, shift_remaining - delta)
	var shift_factor := 1.0 - smoothstep(0.0, 0.20, shift_remaining)
	if not automatic_clutch:
		return (1.0 - clutch_pedal) * shift_factor
	var rolling := smoothstep(0.40, 1.00, shaft_speed / setup.idle_speed)
	var launching := throttle * smoothstep(0.95, 1.85, omega / setup.idle_speed) * 0.65
	return maxf(rolling, launching) * shift_factor * (1.0 - clutch_pedal)
