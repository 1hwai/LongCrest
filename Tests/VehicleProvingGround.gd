extends Node3D


func _ready() -> void:
	$Player.global_transform = $PlayerSpawn.global_transform
	$Player/Head.rotation_degrees.x = -17.0
