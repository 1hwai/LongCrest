extends SceneTree

const Aero = preload("res://Scripts/Vehicles/Dynamics/Aerodynamics.gd")

func _initialize() -> void:
	if "--60" in OS.get_cmdline_user_args():
		Engine.physics_ticks_per_second = 60
	call_deferred("run")

func run() -> void:
	var air: DynamicsBody = load("res://Tests/VehicleFixture.tscn").instantiate()
	var control: DynamicsBody = load("res://Tests/VehicleFixture.tscn").instantiate()
	air.position = Vector3(-5, 40, 0)
	control.position = Vector3(5, 40, 0)
	air.gravity_scale = 0
	control.gravity_scale = 0
	control.aerodynamics_enabled = false
	root.add_child(air)
	root.add_child(control)
	air.linear_velocity = Vector3(0, 0, -30)
	control.linear_velocity = air.linear_velocity
	for i in roundi(100 * Engine.physics_ticks_per_second / 120.0):
		await physics_frame
	var q10 := Aero.pressure(Vector3.FORWARD * 10, air.setup.air_density)
	var q30 := Aero.pressure(Vector3.FORWARD * 30, air.setup.air_density)
	print("G drag 10/30 m/s N=",q10 * air.setup.drag_area,"/",q30 * air.setup.drag_area,
		" downforce front/rear at 30 N=", q30 * air.setup.downforce_area,
		" air vs control=",air.linear_velocity," / ",control.linear_velocity)
	quit(0 if Aero.pressure(Vector3.ZERO, air.setup.air_density) == 0.0
		and is_equal_approx(q30 / q10, 9.0) and air.linear_velocity.z > control.linear_velocity.z + 0.25
		and air.linear_velocity.y < -0.04 else 1)
