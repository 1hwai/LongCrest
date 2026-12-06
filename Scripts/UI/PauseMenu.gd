extends CanvasLayer
## Esc pause menu and driving controls screen. Picking an action waits for the
## next key, button or axis movement and binds it through DriveInput.

const MODES := [["realistic", "실차 1:1 (소프트 락)"], ["full", "100% (장치 끝 = 조향 끝)"]]
## Axis travel from its first reported value that completes a capture.
const CAPTURE_TRAVEL := 0.6

var screen: Control
var main_panel: Control
var controls_panel: Control
var prompt_panel: Control
var prompt: Label
var mode_button: OptionButton
var rotation_box: SpinBox
var gain_slider: HSlider
var gain_label: Label
var invert_box: CheckBox
var rows := {}
var capture_action := ""
var capture_kind := ""
var capture_first := {}
var capture_delay := 0.0


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false
	DriveInput.changed.connect(_refresh)
	DriveInput.action_pressed.connect(_on_action)
	_refresh()


func open() -> void:
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show(main_panel)


func close() -> void:
	_end_capture()
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if not capture_action.is_empty():
		get_viewport().set_input_as_handled()
		_capture(event)
		return
	# Esc always pauses; extra pause bindings arrive through DriveInput.
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_toggle()


func _on_action(action: String) -> void:
	if action == "pause" and capture_action.is_empty():
		_toggle()


func _toggle() -> void:
	if not visible:
		open()
	elif controls_panel.visible:
		_show(main_panel)
	else:
		close()


func _process(delta: float) -> void:
	capture_delay = maxf(0.0, capture_delay - delta)
	if not controls_panel.visible:
		return
	for action in rows:
		var bar: ProgressBar = rows[action].value
		bar.value = DriveInput.steering_position() * -1.0 if action == "steering" else DriveInput.strength(action)


func _capture(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		_end_capture()
		return
	if capture_delay > 0.0:
		return
	if event is InputEventKey and event.pressed and not event.echo and capture_kind != "wheel":
		_finish({"type": "key", "key": event.physical_keycode})
	elif event is InputEventJoypadButton and event.pressed and capture_kind != "wheel":
		var binding := {"type": "button", "button": event.button_index}
		binding.merge(DriveInput.device_spec(event.device))
		_finish(binding)
	elif event is InputEventJoypadMotion:
		var key := "%d:%d" % [event.device, event.axis]
		if not capture_first.has(key):
			capture_first[key] = event.axis_value
			return
		var travel: float = event.axis_value - capture_first[key]
		if absf(travel) < CAPTURE_TRAVEL:
			return
		var binding := {"type": "axis", "axis": event.axis, "invert": capture_kind == "wheel" and travel < 0.0}
		if capture_kind != "wheel":
			# Gamepad sticks and triggers rest at 0. Other joypad axes, such
			# as pedals, rest at the end opposite to the travel.
			var end := signf(travel)
			var pad := Input.is_joy_known(event.device)
			binding.merge({"rest": 0.0 if pad else -end, "end": end, "deadzone": 0.1 if pad else 0.025})
		binding.merge(DriveInput.device_spec(event.device))
		_finish(binding)


func _start_capture(action: String, kind: String, label: String) -> void:
	capture_action = action
	capture_kind = kind
	capture_first.clear()
	capture_delay = 0.3
	prompt.text = "%s\n\n%s\n\nEsc: 취소" % [label,
		"핸들을 오른쪽으로 돌리세요" if kind == "wheel" else "입력 장치를 조작하세요"]
	prompt_panel.visible = true


func _finish(binding: Dictionary) -> void:
	DriveInput.bind(capture_action, binding)
	_end_capture()


func _end_capture() -> void:
	capture_action = ""
	if prompt_panel != null:
		prompt_panel.visible = false


func _show(panel: Control) -> void:
	main_panel.visible = panel == main_panel
	controls_panel.visible = panel == controls_panel
	_refresh()


func _refresh() -> void:
	if rows.is_empty():
		return
	for action in rows:
		var texts := []
		for binding in DriveInput.bindings.get(action, []):
			texts.append(DriveInput.describe(binding))
		rows[action].label.text = ", ".join(texts) if not texts.is_empty() else "-"
	var settings := DriveInput.settings
	for i in MODES.size():
		if MODES[i][0] == settings.steering_mode:
			mode_button.select(i)
	rotation_box.set_value_no_signal(settings.wheel_rotation)
	gain_slider.set_value_no_signal(settings.ffb_gain)
	gain_label.text = "%d%%" % roundi(settings.ffb_gain * 100.0)
	invert_box.set_pressed_no_signal(settings.ffb_invert)


func _set_setting(key: String, value: Variant) -> void:
	DriveInput.settings[key] = value
	DriveInput.save()


func _build() -> void:
	var theme := Theme.new()
	theme.default_font_size = 18
	screen = Control.new()
	screen.theme = theme
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.add_child(center)

	main_panel = PanelContainer.new()
	center.add_child(main_panel)
	var main_box := _vbox(main_panel)
	main_box.custom_minimum_size = Vector2(320, 0)
	_title(main_box, "일시정지")
	_button(main_box, "계속", close)
	_button(main_box, "조작 설정", func() -> void: _show(controls_panel))
	_button(main_box, "게임 종료", func() -> void: get_tree().quit())

	controls_panel = PanelContainer.new()
	controls_panel.custom_minimum_size = Vector2(1100, 680)
	center.add_child(controls_panel)
	var box := _vbox(controls_panel)
	_title(box, "조작 설정")
	var options := GridContainer.new()
	options.columns = 4
	box.add_child(options)
	_text(options, "휠 조향 방식")
	mode_button = OptionButton.new()
	for mode in MODES:
		mode_button.add_item(mode[1])
	mode_button.item_selected.connect(func(index: int) -> void: _set_setting("steering_mode", MODES[index][0]))
	options.add_child(mode_button)
	_text(options, "휠 회전각 (드라이버 설정과 같게)")
	rotation_box = SpinBox.new()
	rotation_box.min_value = 180
	rotation_box.max_value = 1440
	rotation_box.step = 10
	rotation_box.suffix = "°"
	rotation_box.value_changed.connect(func(value: float) -> void: _set_setting("wheel_rotation", value))
	options.add_child(rotation_box)
	_text(options, "FFB 세기")
	var gain_row := HBoxContainer.new()
	gain_slider = HSlider.new()
	gain_slider.max_value = 1.0
	gain_slider.step = 0.05
	gain_slider.custom_minimum_size = Vector2(180, 0)
	gain_slider.value_changed.connect(func(value: float) -> void: _set_setting("ffb_gain", value))
	gain_row.add_child(gain_slider)
	gain_label = _text(gain_row, "")
	options.add_child(gain_row)
	_text(options, "FFB 방향 반전")
	invert_box = CheckBox.new()
	invert_box.toggled.connect(func(on: bool) -> void: _set_setting("ffb_invert", on))
	options.add_child(invert_box)
	box.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for entry in DriveInput.ACTIONS:
		var action: String = entry[0]
		var kind: String = entry[2]
		_text(grid, entry[1]).custom_minimum_size = Vector2(190, 0)
		var label := _text(grid, "-")
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		var bar := ProgressBar.new()
		bar.min_value = -1.0 if kind == "wheel" else 0.0
		bar.max_value = 1.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(110, 18)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(bar)
		_button(grid, "설정", _start_capture.bind(action, kind, entry[1]))
		var invert := _button(grid, "반전", DriveInput.toggle_invert.bind(action))
		invert.disabled = kind == "button"
		_button(grid, "지우기", DriveInput.clear.bind(action))
		rows[action] = {"label": label, "value": bar}

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(bottom)
	_button(bottom, "기본값 복원", DriveInput.reset_to_defaults)
	_button(bottom, "뒤로", func() -> void: _show(main_panel))

	prompt_panel = PanelContainer.new()
	prompt_panel.visible = false
	center.add_child(prompt_panel)
	prompt = Label.new()
	prompt.add_theme_font_size_override("font_size", 28)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.custom_minimum_size = Vector2(560, 220)
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_panel.add_child(prompt)


func _vbox(parent: Control) -> VBoxContainer:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	parent.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	return box


func _title(parent: Control, text: String) -> void:
	var label := _text(parent, text)
	label.add_theme_font_size_override("font_size", 28)


func _text(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button
