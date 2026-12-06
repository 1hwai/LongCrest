class_name VehicleSetup
extends Resource

enum Layout { FWD, RWD, AWD }
enum TireContact { FACETED, CYLINDER, COMPLIANT }

@export var mass := 1200.0
@export var center_of_mass := Vector3(0, 0.6, 0)
@export var inertia := Vector3(1500, 1600, 400)
## When populated, `mass` remains the complete vehicle total. `sprung_inertia`
## retains the full assembly's rotational inertia about the sprung CoM (minus
## the wheel spin DOF), while unsprung translation is represented separately.
@export var sprung_mass := 0.0
@export var sprung_center_of_mass := Vector3.ZERO
## Full roll/pitch/yaw inertia at the sprung CoM, with wheel spin removed.
@export var sprung_inertia := Vector3.ZERO
@export var unsprung_masses := PackedFloat32Array()
## Effective unsprung CoM offsets from the wheel-center rest pose, FL, FR, RL, RR.
@export var unsprung_com_offsets := PackedVector3Array()
## Positions and all indexed arrays are FL, FR, RL, RR.
@export var mounts := PackedVector3Array()
@export var radius := 0.31
## Radial compliance values are initial estimates for the rigid tread assembly.
@export var tire_contact := TireContact.COMPLIANT
## Estimated mean contact pressure and effective tread width for the patch.
@export_range(50000.0, 400000.0, 1000.0) var tire_patch_pressure := 185000.0
@export_range(0.05, 0.5, 0.005) var tire_patch_width := 0.22
@export var tire_radial_stiffness := 200000.0
@export var tire_radial_damping := 900.0
@export var tire_radial_travel := 0.045
@export var tire_tread_mass := 8.0
# Separate wheel rigid-body data from the wheel mass bake.
@export var wheel_mass := 25.5
@export var wheel_com_inset := 0.017047
@export var wheel_transverse_inertia := Vector2(0.637481, 0.637442)
@export var wheel_inertia := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
@export var rest := 0.46
@export var bump := 0.15
@export var rebound := 0.32
@export var spring := Vector2(120000, 95000)
## DriveTest/EAWRC-mapped wheel-equivalent anti-roll stiffness (N/m).
@export var anti_roll_bar := Vector2.ZERO
@export var compression := Vector2(3000, 3000)
@export var relaxation := Vector2(3600, 3600)
## Fast branches change the slope above the shaft speed threshold.
@export var fast_damping_threshold := Vector2.ZERO
@export var fast_compression := Vector2(3000, 3000)
@export var fast_relaxation := Vector2(3600, 3600)
@export var bump_stop_rate := 300000.0
## Tire force curve (Pacejka Magic Formula shape). Peak friction and slip
## stiffnesses are for the reference surface (tire_grip 1) at the reference
## load; surfaces scale them through their tire_* metadata.
@export var friction := 1.1
## Longitudinal (N per unit slip ratio) and cornering (N/rad) stiffness.
@export var longitudinal_stiffness := 80000.0
@export var lateral_stiffness := 90000.0
## Load at which friction and stiffness apply. Zero means a quarter of the
## vehicle weight.
@export var tire_reference_load := 0.0
## Slip ratio and slip angle (rad) at peak force.
@export var tire_peak_slip_ratio := 0.12
@export var tire_peak_slip_angle := 0.14
## Fully sliding force over peak force.
@export_range(0.3, 1.0, 0.01) var tire_sliding_ratio := 0.88
## Change of peak friction per unit of (load - reference) / reference
## (Magic Formula pDy2).
@export_range(-0.5, 0.0, 0.01) var tire_load_sensitivity := -0.1
@export var rolling_resistance := 0.015
@export var steering_limit := 0.52
## Keyboard and gamepad command rate (rad/s). Racing wheels bypass it.
@export var steering_rate := 2.0
## Handwheel angle over centre-line road wheel angle.
@export var steering_ratio := 15.0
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
