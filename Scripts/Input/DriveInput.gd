extends Node
## Driving controls from keyboard, gamepads, wheels and shifters. Bindings are
## saved to user://controls.cfg; defaults come from
## `driving/input/default_controls`. Polled once per physics tick before the
## vehicles, so `just_pressed` edges are valid for that tick.
##
## Binding dictionaries:
##   {"type": "key", "key": physical_keycode}
##   {"type": "button", "button": index, <device>}
##   {"type": "axis", "axis": index, "rest": r, "end": e, "deadzone": d, "invert": bool, <device>}
## <device> is {"pad": true} for any known gamepad, otherwise
## {"vendor", "product", "guid", "name"} of the joypad.
## A "wheel" action uses the whole axis: its value is -1..1, positive right
## before `invert`.

signal changed
## Emitted on the physics tick a button-kind action is pressed.
signal action_pressed(action: String)

const USER_PATH := "user://controls.cfg"
const AXIS_COUNT := 10
const BUTTON_COUNT := 64
## Strength at which a binding counts as pressed or as a deliberate input.
const PRESS := 0.5
const SOURCE := 0.3

## [id, label, kind]; kind is "wheel", "analog" or "button".
const ACTIONS := [
	["steering", "조향 (휠 축)", "wheel"],
	["steer_left", "왼쪽 조향", "analog"],
	["steer_right", "오른쪽 조향", "analog"],
	["throttle", "엑셀", "analog"],
	["brake", "브레이크", "analog"],
	["clutch", "클러치", "analog"],
	["handbrake", "핸드브레이크", "analog"],
	["gear_up", "기어 올림", "button"],
	["gear_down", "기어 내림", "button"],
	["gear_reverse", "후진 (H 시프터)", "button"],
	["gear_1", "1단 (H 시프터)", "button"],
	["gear_2", "2단 (H 시프터)", "button"],
	["gear_3", "3단 (H 시프터)", "button"],
	["gear_4", "4단 (H 시프터)", "button"],
	["gear_5", "5단 (H 시프터)", "button"],
	["gear_6", "6단 (H 시프터)", "button"],
	["gear_7", "7단 (H 시프터)", "button"],
	["ignition", "시동", "button"],
	["auto_clutch", "자동 클러치 전환", "button"],
	["camera", "카메라 전환", "button"],
	["recover", "차량 복구", "button"],
	["record", "주행 녹화 시작·정지", "button"],
	["pause", "일시정지 (Esc 고정)", "button"],
]

var bindings := {}
var settings := {}
## Last deliberate input source, a DynamicsController.InputDevice value.
var source := 0
var _strength := {}
var _pressed := {}
var _just_pressed := {}
var _just_released := {}
var _steering := 0.0
var _joypads := []
var _reported := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -100
	Input.joy_connection_changed.connect(func(_device: int, _connected: bool) -> void: _scan())
	_scan()
	load_bindings()
	if has_wheel():
		source = DynamicsController.InputDevice.STEERING_WHEEL


## Saved user values over the defaults; actions added since the user file
## was written keep their defaults.
func load_bindings() -> void:
	var config := _defaults()
	var user := ConfigFile.new()
	if user.load(USER_PATH) == OK:
		for section in user.get_sections():
			for key in user.get_section_keys(section):
				config.set_value(section, key, user.get_value(section, key))
	_read(config)


## Loads the defaults without touching the saved user file (used by tests).
func load_defaults() -> void:
	_read(_defaults())


func _defaults() -> ConfigFile:
	var config := ConfigFile.new()
	config.load(String(ProjectSettings.get_setting("driving/input/default_controls", "res://Assets/Input/DefaultControls.cfg")))
	return config


func reset_to_defaults() -> void:
	load_defaults()
	save()


func save() -> void:
	var config := ConfigFile.new()
	for key in settings:
		config.set_value("settings", key, settings[key])
	for action in bindings:
		var stored := []
		for binding in bindings[action]:
			var copy := {}
			for key in binding:
				if not String(key).begins_with("_"):
					copy[key] = binding[key]
			stored.append(copy)
		config.set_value("bindings", action, stored)
	config.save(USER_PATH)
	changed.emit()


## Adds a binding, replacing one of this action from the same device.
func bind(action: String, binding: Dictionary) -> void:
	var list: Array = bindings.get(action, [])
	if _kind(action) == "wheel":
		list.clear()
	list = list.filter(func(other: Dictionary) -> bool: return not _same_device(other, binding))
	list.append(binding)
	bindings[action] = list
	save()


func clear(action: String) -> void:
	bindings[action] = []
	save()


func toggle_invert(action: String) -> void:
	for binding in bindings.get(action, []):
		if binding.type == "axis":
			binding.invert = not binding.get("invert", false)
	save()


func strength(action: String) -> float:
	return _strength.get(action, 0.0)


func is_pressed(action: String) -> bool:
	return _pressed.get(action, false)


func just_pressed(action: String) -> bool:
	return _just_pressed.get(action, false)


func just_released(action: String) -> bool:
	return _just_released.get(action, false)


## Whole-axis steering position, -1..1 positive left (vehicle convention).
func steering_position() -> float:
	return _steering


func has_wheel() -> bool:
	for binding in bindings.get("steering", []):
		if not _devices(binding).is_empty():
			return true
	return false


func describe(binding: Dictionary) -> String:
	if binding.type == "key":
		return OS.get_keycode_string(binding.key)
	var device := "패드" if binding.get("pad", false) else String(binding.get("name", "장치"))
	if binding.type == "button":
		return "%s 버튼 %d" % [device, binding.button]
	var text := "%s 축 %d" % [device, binding.axis]
	if binding.has("end") and binding.get("rest", 0.0) == 0.0:
		text += "+" if binding.end > 0.0 else "-"
	return text + (" (반전)" if binding.get("invert", false) else "")


func device_spec(device: int) -> Dictionary:
	if Input.is_joy_known(device):
		return {"pad": true}
	var info := Input.get_joy_info(device)
	return {"vendor": int(info.get("vendor_id", "0")), "product": int(info.get("product_id", "0")),
		"guid": Input.get_joy_guid(device), "name": Input.get_joy_name(device)}


func _physics_process(_delta: float) -> void:
	for entry in ACTIONS:
		var action: String = entry[0]
		var was: bool = _pressed.get(action, false)
		var value := 0.0
		for binding in bindings.get(action, []):
			var s := _binding_value(binding)
			if entry[2] == "wheel":
				_steering = -s
				continue
			if s > SOURCE and binding.get("_s", 0.0) <= SOURCE:
				source = _source_of(binding)
			binding._s = s
			value = maxf(value, s)
		_strength[action] = value
		_pressed[action] = value > PRESS
		_just_pressed[action] = _pressed[action] and not was
		_just_released[action] = was and not _pressed[action]
		if entry[2] == "button" and _just_pressed[action]:
			action_pressed.emit(action)


func _binding_value(binding: Dictionary) -> float:
	if binding.type == "key":
		return 1.0 if Input.is_physical_key_pressed(binding.key) else 0.0
	var value := 0.0
	for device in _devices(binding):
		if binding.type == "button":
			value = maxf(value, float(Input.is_joy_button_pressed(device, binding.button)))
			continue
		var raw := Input.get_joy_axis(device, binding.axis)
		var key: int = device * AXIS_COUNT + int(binding.axis)
		if raw != 0.0:
			_reported[key] = true
		if not binding.has("end"):
			return -raw if binding.get("invert", false) else raw
		# Godot reports 0 until an axis first moves, which is half travel for
		# a pedal resting at an end. Such an axis stays released until then.
		var rest: float = binding.rest
		if rest != 0.0 and not _reported.has(key):
			continue
		var s := clampf((raw - rest) / (float(binding.end) - rest), 0.0, 1.0)
		if binding.get("invert", false):
			s = 1.0 - s
		var deadzone: float = binding.get("deadzone", 0.0)
		value = maxf(value, clampf((s - deadzone) / (1.0 - deadzone), 0.0, 1.0))
	return value


func _source_of(binding: Dictionary) -> int:
	if binding.type == "key":
		return DynamicsController.InputDevice.KEYBOARD
	if binding.get("pad", false):
		return DynamicsController.InputDevice.GAMEPAD
	return DynamicsController.InputDevice.STEERING_WHEEL


func _devices(binding: Dictionary) -> Array:
	var result := []
	for joypad in _joypads:
		if binding.get("pad", false):
			if joypad.known:
				result.append(joypad.index)
		elif binding.get("vendor", 0) != 0 and joypad.vendor == binding.vendor and joypad.product == binding.get("product", 0):
			result.append(joypad.index)
		elif binding.get("vendor", 0) == 0 and joypad.guid == binding.get("guid", ""):
			result.append(joypad.index)
	return result


func _same_device(a: Dictionary, b: Dictionary) -> bool:
	if a.type == "key" or b.type == "key":
		return a.type == b.type
	if a.get("pad", false) or b.get("pad", false):
		return a.get("pad", false) == b.get("pad", false)
	return a.get("vendor", 0) == b.get("vendor", 0) and a.get("product", 0) == b.get("product", 0) and a.get("guid", "") == b.get("guid", "")


func _kind(action: String) -> String:
	for entry in ACTIONS:
		if entry[0] == action:
			return entry[2]
	return ""


func _scan() -> void:
	_joypads.clear()
	_reported.clear()
	for device in Input.get_connected_joypads():
		var info := Input.get_joy_info(device)
		_joypads.append({"index": device, "known": Input.is_joy_known(device), "guid": Input.get_joy_guid(device),
			"vendor": int(info.get("vendor_id", "0")), "product": int(info.get("product_id", "0"))})


func _read(config: ConfigFile) -> void:
	settings = {
		"steering_mode": "realistic",
		"wheel_rotation": 900.0,
		"ffb_gain": float(ProjectSettings.get_setting("driving/ffb/gain", 0.5)),
		"ffb_invert": bool(ProjectSettings.get_setting("driving/ffb/invert", false)),
	}
	for key in settings.keys():
		settings[key] = config.get_value("settings", key, settings[key])
	bindings.clear()
	for entry in ACTIONS:
		bindings[entry[0]] = config.get_value("bindings", entry[0], []).duplicate(true)
	changed.emit()
