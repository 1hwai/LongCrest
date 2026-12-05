extends Node3D

const GRAVEL_STIFFNESS := &"tire_surface_stiffness"
const GRAVEL_TRAVEL := &"tire_surface_travel"
const GRAVEL_DAMPING := &"tire_surface_damping"

## Dry roadside ground is estimated at 80% of the base gravel grip.
@export_range(0.0, 2.0) var terrain_grip := 0.8


## Whole-patch equivalent rate (N/m). Zero selects rigid gravel.
@export_range(0.0, 2000000.0, 10000.0) var gravel_stiffness := 600000.0
@export_range(0.0, 24000.0, 500.0) var gravel_damping := 12000.0
@export_range(0.0, 0.05, 0.001) var gravel_travel := 0.015


func _ready() -> void:
	var terrain_material := PhysicsMaterial.new()
	terrain_material.friction = terrain_grip
	for body in $Terrain.find_children("*", "StaticBody3D", true, false):
		body.set_meta("tire_grip", terrain_grip)
		if body.physics_material_override == null:
			body.physics_material_override = terrain_material
	for body in $Road.find_children("*", "StaticBody3D", true, false):
		body.set_meta(GRAVEL_STIFFNESS, gravel_stiffness)
		body.set_meta(GRAVEL_TRAVEL, gravel_travel)
		body.set_meta(GRAVEL_DAMPING, gravel_damping)
