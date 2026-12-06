extends Node3D

const GRAVEL_STIFFNESS := &"tire_surface_stiffness"
const GRAVEL_TRAVEL := &"tire_surface_travel"
const GRAVEL_DAMPING := &"tire_surface_damping"

## Grip and slip-curve shape relative to the reference tire surface (dry
## asphalt). Average peak/sliding friction (Wong, Theory of Ground Vehicles,
## 2nd ed., p. 26): dry asphalt 0.85/0.75, gravel 0.60/0.55, dry earth road
## 0.68/0.65. Gravel grip is 0.60/0.85 of asphalt.
@export_range(0.0, 2.0) var gravel_grip := 0.71
@export_range(0.3, 1.0) var gravel_sliding_ratio := 0.92
## Loose surfaces peak at larger slip than hard ones or flatten out
## (El-Razaz, Lateral Tyre Forces on Off-Road Surfaces, thesis). The factor
## itself is an estimate.
@export_range(0.5, 4.0) var gravel_slip_scale := 2.0
## Dry roadside ground is estimated at 80% of the gravel grip.
@export_range(0.0, 2.0) var terrain_grip := 0.57
@export_range(0.3, 1.0) var terrain_sliding_ratio := 0.95
@export_range(0.5, 4.0) var terrain_slip_scale := 2.0


## Whole-patch equivalent rate (N/m). Zero selects rigid gravel.
@export_range(0.0, 2000000.0, 10000.0) var gravel_stiffness := 600000.0
@export_range(0.0, 24000.0, 500.0) var gravel_damping := 12000.0
@export_range(0.0, 0.05, 0.001) var gravel_travel := 0.015


func _ready() -> void:
	var terrain_material := PhysicsMaterial.new()
	terrain_material.friction = terrain_grip
	for body in $Terrain.find_children("*", "StaticBody3D", true, false):
		body.set_meta("tire_grip", terrain_grip)
		body.set_meta(&"tire_sliding_ratio", terrain_sliding_ratio)
		body.set_meta(&"tire_slip_scale", terrain_slip_scale)
		if body.physics_material_override == null:
			body.physics_material_override = terrain_material
	for body in $Road.find_children("*", "StaticBody3D", true, false):
		body.set_meta("tire_grip", gravel_grip)
		body.set_meta(&"tire_sliding_ratio", gravel_sliding_ratio)
		body.set_meta(&"tire_slip_scale", gravel_slip_scale)
		body.set_meta(GRAVEL_STIFFNESS, gravel_stiffness)
		body.set_meta(GRAVEL_TRAVEL, gravel_travel)
		body.set_meta(GRAVEL_DAMPING, gravel_damping)
