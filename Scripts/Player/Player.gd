class_name LongCrestPlayer
extends CharacterBody3D

const STANDING_HEIGHT := 1.80
const CROUCH_HEIGHT := 1.15
const WALK_SPEED := 1.5
const SPRINT_SPEED := 4.0
const CROUCH_SPEED := 1.0
const JUMP_SPEED := 4.0
const LOOK_SENSITIVITY := 0.002

@onready var body_collision: CollisionShape3D = $CollisionShape3D
@onready var head: Node3D = $Head
@onready var interaction_ray: RayCast3D = $Head/InteractionRay
@onready var capsule: CapsuleShape3D = body_collision.shape
@onready var standing_shape := capsule.duplicate() as CapsuleShape3D
@onready var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

var crouched := false
var mouse_captured := false
var interaction_requested := false
var driving := false


func _ready() -> void:
	interaction_ray.add_exception(self)
	_set_mouse_captured(true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("release_mouse"):
		_set_mouse_captured(false)
		return

	if not mouse_captured:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_set_mouse_captured(true)
		return

	if driving:
		return

	if event is InputEventMouseMotion:
		rotate_y(-event.screen_relative.x * LOOK_SENSITIVITY)
		head.rotation.x = clampf(
			head.rotation.x - event.screen_relative.y * LOOK_SENSITIVITY,
			deg_to_rad(-89.0), deg_to_rad(89.0)
		)
	elif event.is_action_pressed("interact"):
		interaction_requested = true


func _physics_process(delta: float) -> void:
	if mouse_captured:
		_update_crouch(Input.is_action_pressed("crouch"))

	var direction := Vector2.ZERO
	if mouse_captured:
		direction = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var motion := transform.basis * Vector3(direction.x, 0.0, direction.y)
	var speed := WALK_SPEED
	if crouched:
		speed = CROUCH_SPEED
	elif Input.is_action_pressed("sprint"):
		speed = SPRINT_SPEED
	velocity.x = motion.x * speed
	velocity.z = motion.z * speed

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif mouse_captured and not crouched and Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_SPEED

	move_and_slide()

	if interaction_requested:
		interaction_requested = false
		if mouse_captured:
			_interact()


func begin_driving(seat: Transform3D) -> void:
	driving = true
	interaction_requested = false
	set_physics_process(false)
	body_collision.set_deferred("disabled", true)
	velocity = Vector3.ZERO
	global_transform = seat


func can_stand_at(feet: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = standing_shape
	query.transform.origin = feet + Vector3.UP * (STANDING_HEIGHT * 0.5)
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func end_driving(feet: Vector3, yaw: float) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, yaw), feet)
	head.rotation.x = 0.0
	crouched = false
	capsule.height = STANDING_HEIGHT
	body_collision.position.y = STANDING_HEIGHT * 0.5
	head.position.y = STANDING_HEIGHT - 0.15
	body_collision.set_deferred("disabled", false)
	$Head/Camera3D.make_current()
	_set_mouse_captured(true)
	driving = false
	set_physics_process(true)


func _set_mouse_captured(captured: bool) -> void:
	mouse_captured = captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


func _update_crouch(wants_crouch: bool) -> void:
	if wants_crouch == crouched:
		return
	if not wants_crouch and not can_stand_at(global_position + Vector3.UP * safe_margin):
		return

	crouched = wants_crouch
	capsule.height = CROUCH_HEIGHT if crouched else STANDING_HEIGHT
	body_collision.position.y = capsule.height * 0.5
	head.position.y = capsule.height - 0.15


func _interact() -> void:
	interaction_ray.force_raycast_update()
	var target := interaction_ray.get_collider() as Node
	while target != null:
		if target is Interactable:
			target.interact(self)
			return
		target = target.get_parent()
