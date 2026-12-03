class_name VehicleSetup
extends Resource

enum Layout { FWD, RWD, AWD }

@export var mass := 1200.0
@export var center_of_mass := Vector3(0, 0.6, 0)
@export var inertia := Vector3(1500, 1600, 400)
## Positions and all indexed arrays are FL, FR, RL, RR.
@export var mounts := PackedVector3Array()
@export var radius := 0.31
@export var wheel_inertia := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
@export var rest := 0.46
@export var bump := 0.15
@export var rebound := 0.32
@export var spring := Vector2(120000, 95000)
@export var compression := Vector2(3000, 3000)
@export var relaxation := Vector2(3600, 3600)
@export var bump_stop_rate := 300000.0
@export var friction := 1.1
@export var longitudinal_stiffness := 80000.0
@export var lateral_stiffness := 90000.0
@export var rolling_resistance := 0.015
@export var steering_limit := 0.52
@export var steering_rate := 2.0
## Curve points are (rad/s, N⋅m).
@export var torque_curve := PackedVector2Array()
@export var engine_inertia := 0.35
@export var idle_speed := 99.48377
@export var stall_speed := 57.59587
@export var limit_speed := 837.75804
@export var clutch_capacity := 650.0
@export var clutch_viscosity := 18.0
@export var gears := PackedFloat32Array([3.6, 2.3, 1.65, 1.28, 1.0])
@export var reverse := 3.2
@export var final_drive := 4.11
@export var layout := Layout.AWD
@export var front_share := 0.5
@export var brake_torque := 800.0
@export var front_brake_share := 0.64
@export var air_density := 1.225
@export var drag_area := 1.25
@export var downforce_area := Vector2(0.10, 0.20)
@export var drag_center := Vector3.ZERO
@export var front_aero_center := Vector3(0, -0.10, -1.45)
@export var rear_aero_center := Vector3(0, -0.10, 1.65)
