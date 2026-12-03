extends Node3D

## Dry roadside ground is estimated at 80% of the base gravel grip.
@export_range(0.0, 2.0) var terrain_grip := 0.8


func _ready() -> void:
	for body in $Terrain.find_children("*", "StaticBody3D", true, false):
		body.set_meta("tire_grip", terrain_grip)
