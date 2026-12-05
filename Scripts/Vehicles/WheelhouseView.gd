extends CanvasLayer

const FIRST_PART_LAYER := 15
const PIPE_LAYER := 1 << 19
const CORNERS := ["FL", "FR", "RL", "RR"]
const PART_PREFIXES := [
	"Upright_", "Wheel_", "Wishbone_", "Strut_", "Spring_", "Clevis_",
	"TieRod_", "ToeControlLink_", "HalfShaft_", "CV_Boot_",
]

var car: Node3D
var viewport: SubViewport
var camera: Camera3D
var label: Label
var pipes: Array[MeshInstance3D] = []
var corner := 0
var skeleton := false


func configure(vehicle: Node3D) -> void:
	car = vehicle
	layer = 3
	var frame := SubViewportContainer.new()
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	frame.offset_left = -370
	frame.offset_right = -12
	frame.offset_top = 12
	frame.offset_bottom = 233
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport = SubViewport.new()
	viewport.size = Vector2i(358, 196)
	viewport.world_3d = car.get_world_3d()
	frame.add_child(viewport)

	camera = Camera3D.new()
	camera.near = 0.025
	camera.fov = 68.0
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color(0.08, 0.1, 0.13)
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	camera.environment.ambient_light_energy = 0.6
	viewport.add_child(camera)
	camera.make_current()

	label = Label.new()
	label.position = Vector2(6, 197)
	frame.add_child(label)
	for color in [Color.ORANGE, Color.ORANGE, Color.MAGENTA, Color.CYAN, Color.VIOLET, Color.RED]:
		_add_pipe(color)
	car.cockpit_camera.cull_mask &= ~PIPE_LAYER
	car.chase_camera.cull_mask &= ~PIPE_LAYER
	_mark_parts(car.model)
	_set_open(false)
	car.driver_changed.connect(_driver_changed)


func _add_pipe(color: Color) -> void:
	var pipe := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.008
	mesh.bottom_radius = 0.008
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 0
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	pipe.mesh = mesh
	pipe.material_override = material
	pipe.layers = PIPE_LAYER
	pipe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	car.add_child(pipe)
	pipes.append(pipe)


func _mark_parts(node: Node, include := false, part_corner := -1) -> void:
	var name_text := String(node.name)
	for prefix in PART_PREFIXES:
		include = include or name_text.begins_with(prefix)
	if include and part_corner == -1:
		for index in CORNERS.size():
			if ("_" + CORNERS[index]) in name_text:
				part_corner = index
				break
	if part_corner >= 0 and node is MeshInstance3D:
		node.layers |= 1 << (FIRST_PART_LAYER + part_corner)
	for child in node.get_children():
		_mark_parts(child, include, part_corner)


func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(car.driver):
		return
	if event.is_action_pressed("wheelhouse_view"):
		_set_open(not visible)
	elif visible and event.is_action_pressed("wheelhouse_corner"):
		corner = (corner + 1) % CORNERS.size()
		_update_layers()
	elif visible and event.is_action_pressed("wheelhouse_lines"):
		skeleton = not skeleton
		_update_layers()


func _driver_changed(occupied: bool) -> void:
	if not occupied:
		_set_open(false)


func _set_open(enabled: bool) -> void:
	visible = enabled
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if enabled else SubViewport.UPDATE_DISABLED
	set_process(enabled)
	_update_layers()


func _update_layers() -> void:
	camera.cull_mask = PIPE_LAYER if skeleton else 1 << (FIRST_PART_LAYER + corner)
	for pipe in pipes:
		pipe.visible = visible and skeleton
	label.text = "%s   F9 닫기   F10 바퀴 전환   F11 %s" % [CORNERS[corner], "부품" if skeleton else "연결선"]


func _process(_delta: float) -> void:
	var hub := car.to_local(car.spins[corner].global_position)
	var side := signf(hub.x)
	var end := signf(hub.z)
	var eye := Vector3(-side * 0.65, 0.25, end * 0.58)
	camera.global_position = car.to_global(hub + eye)
	camera.look_at(car.to_global(hub + Vector3(-side * 0.18, 0.32, 0.0)), car.global_basis.y)
	if not skeleton:
		return
	var rig: RefCounted = car.suspension_visuals[corner]
	var upright: Transform3D = car.global_transform.affine_inverse() * car.uprights[corner].global_transform
	_pipe(0, rig.arm_inner_a, rig.arm_tip)
	_pipe(1, rig.arm_inner_b, rig.arm_tip)
	_pipe(2, rig.strut_upper, upright * rig.lower_in_upright)
	_pipe(3, rig.steering_anchor, upright * rig.steering_outer_local)
	_pipe(4, rig.shaft_inner, upright * rig.shaft_outer_local)
	_pipe(5, rig.arm_tip, upright * rig.ball_in_upright)


func _pipe(index: int, from: Vector3, to: Vector3) -> void:
	var pipe := pipes[index]
	var offset := to - from
	var length := offset.length()
	pipe.visible = length > 0.001
	if pipe.visible:
		var rotation := Basis(Quaternion(Vector3.UP, offset / length))
		pipe.transform = Transform3D(rotation.scaled_local(Vector3(1.0, length, 1.0)), from.lerp(to, 0.5))
