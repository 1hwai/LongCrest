class_name DriveableVehicle
extends DynamicsBody

signal driver_changed(occupied: bool)

const STOP_SPEED := 0.35
const WheelhouseView = preload("res://Scripts/Vehicles/WheelhouseView.gd")
const SuspensionVisual = preload("res://Scripts/Vehicles/S1E2SuspensionVisual.gd")


@export var sound_reference_rpm := 5000.0
@export var wheel_spin_names: PackedStringArray
@export var wheel_upright_names: PackedStringArray
@export var wheel_caliper_names: PackedStringArray
@export var s1e2_suspension_visuals := false
@export var reduced_suspension := true

@onready var model: Node3D = $VisualRig
@onready var cockpit_camera: Camera3D = $CockpitCamera
@onready var chase_arm: SpringArm3D = $ChaseCameraRig
@onready var chase_camera: Camera3D = $ChaseCameraRig/Camera3D
@onready var engine_audio: AudioStreamPlayer3D = $Audio
@onready var gauges: Label = $DrivingHUD/Gauges
@onready var recovery_transform := global_transform
@onready var drive_input: Node = get_node("/root/DriveInput")

var wheelhouse: WheelhouseView
var feedback := preload("res://Scripts/Vehicles/WheelFeedback.gd").new()
var driver: LongCrestPlayer
var chase_view := false
var exit_requested := false
var recovery_requested := false
var spins: Array[Node3D] = []
var uprights: Array[Node3D] = []
var upright_offsets: Array[Transform3D] = []
var spin_bases: Array[Basis] = []
var suspension_visuals: Array[SuspensionVisual] = []


func _ready() -> void:
	super._ready()
	chase_arm.add_excluded_object(get_rid())
	chase_arm.process_mode = Node.PROCESS_MODE_DISABLED
	for i in wheels.size():
		var spin := _find_visual(wheel_spin_names, i)
		var upright := _find_visual(wheel_upright_names, i)
		if upright == null:
			upright = _find_visual(wheel_caliper_names, i)
		spins.append(spin)
		uprights.append(upright)
		spin_bases.append(global_basis.inverse() * spin.global_basis if spin != null else Basis.IDENTITY)
		var offset := Transform3D.IDENTITY
		if upright != null:
			offset = global_transform.affine_inverse() * upright.global_transform
			var hub := to_local(spin.global_position) if spin != null else setup.mounts[i] + Vector3.DOWN * setup.rest
			offset.origin -= hub
		upright_offsets.append(offset)
		if s1e2_suspension_visuals:
			var rig := SuspensionVisual.new()
			rig.configure(self, model, upright, ["FL", "FR", "RL", "RR"][i])
			suspension_visuals.append(rig)
			if reduced_suspension:
				var corner := ReducedCorner.new()
				corner.configure(self, rig, wheels[i], i, to_local(spin.global_position))
				reduced_corners.append(corner)

	if s1e2_suspension_visuals:
		wheelhouse = WheelhouseView.new()
		add_child(wheelhouse)
		wheelhouse.configure(self)


func _find_visual(names: PackedStringArray, index: int) -> Node3D:
	if index >= names.size() or names[index].is_empty():
		return null
	return model.find_child(names[index], true, false) as Node3D


func enter(player: LongCrestPlayer) -> void:
	if is_instance_valid(driver) or linear_velocity.length() > STOP_SPEED:
		return
	feedback.begin()
	driver = player
	driver.begin_driving($DriverSeat.global_transform)
	controls.parked = true
	if drive_input.has_wheel():
		drive_input.source = controls.InputDevice.STEERING_WHEEL
	transmission.gear = 1
	if not engine.running and not engine.starting:
		engine.toggle()
	cockpit_camera.make_current()
	$DrivingHUD.show()
	engine_audio.play()
	driver_changed.emit(true)


func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(driver):
		return
	if event.is_action_pressed("interact"):
		exit_requested = true


func _read_buttons() -> void:
	var input := drive_input
	if input.just_pressed("camera"):
		chase_view = not chase_view
		chase_arm.process_mode = Node.PROCESS_MODE_INHERIT if chase_view else Node.PROCESS_MODE_DISABLED
		if chase_view:
			chase_camera.make_current()
		else:
			cockpit_camera.make_current()
	if input.just_pressed("recover"):
		recovery_requested = true
	if input.just_pressed("ignition"):
		engine.toggle()
	if input.just_pressed("auto_clutch"):
		controls.automatic_clutch = not controls.automatic_clutch
	if input.just_pressed("gear_up"):
		_shift(mini(transmission.gear + 1, setup.gears.size()))
	if input.just_pressed("gear_down") and (transmission.gear > 0 or linear_velocity.length() < STOP_SPEED):
		_shift(maxi(transmission.gear - 1, -1))
	# H-shifter gates hold a gear while pressed and return to neutral on release.
	for gear in range(-1, setup.gears.size() + 1):
		if gear == 0:
			continue
		var action := "gear_reverse" if gear < 0 else "gear_%d" % gear
		if input.just_pressed(action) and (gear > 0 or linear_velocity.length() < STOP_SPEED):
			_shift(gear)
		elif input.just_released(action) and transmission.gear == gear:
			_shift(0)


func _shift(next: int) -> void:
	if next != transmission.gear:
		transmission.gear = next
		controls.shift_remaining = 0.20


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(driver):
		return
	if recovery_requested:
		recovery_requested = false
		_recover()
	if exit_requested:
		exit_requested = false
		if _try_exit():
			return
	_read_buttons()
	controls.read_actions(drive_input, setup)
	feedback.update(self, _delta)
	if controls.throttle > 0.0 and transmission.gear != 0 and not controls.parking:
		controls.parked = false


func _process(_delta: float) -> void:
	for i in wheels.size():
		var wheel := wheels[i]
		var hub_pose := Transform3D(Basis(Vector3.UP, wheel.angle), wheel.hub)
		var upright_pose := hub_pose * upright_offsets[i]
		if reduced_suspension and not reduced_corners.is_empty():
			var corner := reduced_corners[i]
			upright_pose = corner.upright_pose
			suspension_visuals[i].articulate(upright_pose, corner.arm_pose, null, corner.rack_position)
		elif s1e2_suspension_visuals:
			suspension_visuals[i].articulate(upright_pose)
		var spin_basis := Basis(Vector3.LEFT, wheel.spin) * spin_bases[i]
		if reduced_suspension and i < reduced_corners.size() and spins[i] != null:
			var solved := reduced_corners[i]
			var orientation := solved.upright_pose.basis * solved.rest_basis.inverse()
			spins[i].global_transform = global_transform * Transform3D(orientation * spin_basis, wheel.hub)
		elif spins[i] != null:
			spins[i].global_transform = global_transform * hub_pose * Transform3D(spin_basis, Vector3.ZERO)
		if uprights[i] != null:
			uprights[i].global_transform = global_transform * upright_pose

	if is_instance_valid(driver):
		_update_gauges()
		if engine.running or engine.starting or engine.omega > setup.stall_speed:
			if not engine_audio.playing:
				engine_audio.play()
			engine_audio.pitch_scale = clampf(engine.omega * 60.0 / TAU / maxf(sound_reference_rpm, 1.0), 0.45, 1.6)
		elif engine_audio.playing:
			engine_audio.stop()


func _try_exit() -> bool:
	if linear_velocity.length() > STOP_SPEED or angular_velocity.length() > 0.5:
		return false
	var point: Vector3 = $ExitPoint.global_position
	var state := get_world_3d().direct_space_state
	var floor_ray := PhysicsRayQueryParameters3D.create(
		point, point - Vector3.UP * 1.6, 1, [get_rid()]
	)
	var floor_hit := state.intersect_ray(floor_ray)
	if floor_hit.is_empty() or floor_hit.normal.dot(Vector3.UP) < cos(driver.floor_max_angle):
		return false
	if point.y - floor_hit.position.y < 0.2:
		return false
	var feet: Vector3 = floor_hit.position + Vector3.UP * 0.04
	if not driver.can_stand_at(feet):
		return false

	var facing := global_position - feet
	facing.y = 0.0
	driver.end_driving(feet, atan2(-facing.x, -facing.z))
	feedback.stop()
	driver = null
	engine_audio.stop()
	$DrivingHUD.hide()
	chase_view = false
	chase_arm.process_mode = Node.PROCESS_MODE_DISABLED
	controls.steering = 0.0
	controls.throttle = 0.0
	controls.parked = true
	controls.parking = false
	if engine.running or engine.starting:
		engine.toggle()
	driver_changed.emit(false)
	return true


func _recover() -> void:
	var state := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 11
	query.exclude = [get_rid(), driver.get_rid()]
	for node in get_children():
		if node is CollisionShape3D:
			query.shape = node.shape
			query.transform = recovery_transform * node.transform
			if not state.intersect_shape(query, 1).is_empty():
				return

	reset_requested = true
	reset_transform = recovery_transform
	controls.parked = true
	_shift(1)


func _update_gauges() -> void:
	var gear: int = transmission.gear
	var gear_text := str(gear) if gear > 0 else ("R" if gear < 0 else "N")
	gauges.text = "%3.0f km/h   %4.0f RPM   %s" % [
		linear_velocity.length() * 3.6, engine.omega * 60.0 / TAU, gear_text
	]


func _exit_tree() -> void:
	feedback.stop()
