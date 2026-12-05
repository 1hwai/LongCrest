extends SceneTree
## Repeatable raycast-tire and kinematic-link tests on flat and bump surfaces.

const CAR := preload("res://Scenes/Vehicles/S1E2.tscn")
const CORNERS := ["FL", "FR", "RL", "RR"]
const WHEEL_COLUMNS := ["wheel_y_m", "wheel_vy_m_s", "grounded", "contact_z_m",
	"Fz_N", "compression_m", "compression_speed_m_s", "spring_N", "damper_N",
	"bump_stop_N", "Fx_N", "Fy_N", "slip_ratio", "constraint_error_m"]
const BUMP_START_Z := -4.0
const BUMP_LENGTH := 0.75
const BUMP_HEIGHT := 0.03

var hz := 120
var output := "user://tarmac_reduced"
var finite := true


func _initialize() -> void:
	if "--60" in OS.get_cmdline_user_args():
		hz = 60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	Engine.physics_ticks_per_second = hz
	call_deferred("_run")


func _run() -> void:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output)) != OK:
		push_error("Could not create test output directory " + output)
		quit(1)
		return
	await _trial("drop_50mm", 0.0, false, true)
	await _trial("flat_box_8ms", 8.0, false, true)
	await _trial("flat_mesh_8ms", 8.0, false)
	await _trial("bump_4ms", 4.0, true)
	await _trial("bump_8ms", 8.0, true)
	quit(0 if finite else 1)


func _trial(name: String, speed: float, bump: bool, box_floor := false) -> void:
	var floor := _box_floor() if box_floor else _tarmac(bump)
	root.add_child(floor)
	var car: DriveableVehicle = CAR.instantiate()
	car.position.y = 0.10
	car.controls.parked = false
	root.add_child(car)
	for tick in 2 * hz:
		await physics_frame
	if speed == 0.0:
		car.position.y += 0.05
		car.linear_velocity = Vector3.ZERO
	else:
		car.linear_velocity = Vector3(0, 0, -speed)
		for wheel in car.wheels:
			wheel.omega = speed / car.setup.radius

	var path := output.path_join("%s_%d.csv" % [name, hz])
	var csv := FileAccess.open(path, FileAccess.WRITE)
	if csv == null:
		push_error("Could not write " + path)
		finite = false
	else:
		var header := PackedStringArray(["time_s", "chassis_z_m", "speed_m_s",
			"chassis_dy_m", "chassis_vy_m_s", "chassis_ay_m_s2", "pitch_rad", "roll_rad"])
		for corner in CORNERS:
			for column in WHEEL_COLUMNS:
				header.append("%s_%s" % [corner, column])
		csv.store_csv_line(header)
		var settled_y := car.position.y
		var previous_vy := car.linear_velocity.y
		for tick in 3 * hz:
			await physics_frame
			var velocity := car.linear_velocity
			var row := PackedStringArray([str(float(tick + 1) / hz), str(car.position.z),
				str(-velocity.z), str(car.position.y - settled_y), str(velocity.y),
				str((velocity.y - previous_vy) * hz), str(car.rotation.x), str(car.rotation.z)])
			previous_vy = velocity.y
			finite = finite and car.global_transform.is_finite() and velocity.is_finite()
			for index in car.wheels.size():
				var wheel := car.wheels[index]
				var corner := car.reduced_corners[index]
				var hub_world := car.to_global(wheel.hub)
				var hub_velocity := car.linear_velocity + car.angular_velocity.cross(
					hub_world - car.global_position - car.center_of_mass)
				var values: Array = [hub_world.y, hub_velocity.y, int(wheel.grounded),
					wheel.contact.z if wheel.grounded else "", wheel.load, wheel.compression,
					wheel.compression_speed, wheel.spring_force, wheel.damper_force,
					wheel.bump_force, wheel.fx, wheel.fy, wheel.slip, corner.constraint_error]
				for value in values:
					row.append(str(value))
				finite = finite and is_finite(corner.constraint_error) and corner.upright_pose.is_finite()
			csv.store_csv_line(row)
		csv.close()
		print("Reduced tarmac ", name, " ", hz, "Hz: ", ProjectSettings.globalize_path(path))
	car.queue_free()
	floor.queue_free()
	await process_frame


func _box_floor() -> StaticBody3D:
	var shape := BoxShape3D.new()
	shape.size = Vector3(16.0, 1.0, 55.0)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = Vector3(0.0, -0.5, -12.5)
	var floor := StaticBody3D.new()
	floor.add_child(collider)
	return floor


func _tarmac(bump: bool) -> StaticBody3D:
	var stations: Array[Vector2] = [Vector2(15.0, 0.0), Vector2(BUMP_START_Z, 0.0)]
	for segment in range(1, 33):
		var t := float(segment) / 32.0
		var height := 0.5 * BUMP_HEIGHT * (1.0 - cos(TAU * t)) if bump else 0.0
		stations.append(Vector2(BUMP_START_Z - BUMP_LENGTH * t, height))
	stations.append(Vector2(-40.0, 0.0))
	var faces := PackedVector3Array()
	for i in range(stations.size() - 1):
		var a := Vector3(-8.0, stations[i].y, stations[i].x)
		var b := Vector3(8.0, stations[i].y, stations[i].x)
		var c := Vector3(8.0, stations[i + 1].y, stations[i + 1].x)
		var d := Vector3(-8.0, stations[i + 1].y, stations[i + 1].x)
		faces.append_array(PackedVector3Array([a, c, b, a, d, c]))
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	var body := StaticBody3D.new()
	body.add_child(collider)
	return body
