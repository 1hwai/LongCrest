extends Node3D

@onready var fps: Label = $HUD/FPS
var fps_update_elapsed := 0.0


func _ready() -> void:
	$Player.global_transform = $PlayerSpawn.global_transform
	$Player/Head.rotation_degrees.x = -17.0
	fps.text = "%d FPS" % Engine.get_frames_per_second()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fps"):
		fps.visible = not fps.visible
		set_process(fps.visible)
		fps_update_elapsed = 0.25


func _process(delta: float) -> void:
	fps_update_elapsed += delta
	if fps_update_elapsed >= 0.25:
		fps_update_elapsed = 0.0
		fps.text = "%d FPS" % Engine.get_frames_per_second()


func _on_vehicle_driver_changed(occupied: bool) -> void:
	$HUD/Crosshair.visible = not occupied
