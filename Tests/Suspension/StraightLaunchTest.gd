extends SceneTree
## Reproduce a four-second W-only launch on level tarmac.

func _initialize() -> void:
	if "--60" in OS.get_cmdline_user_args():
		Engine.physics_ticks_per_second = 60
	if "--240" in OS.get_cmdline_user_args():
		Engine.physics_ticks_per_second = 240
	call_deferred("run")


func run() -> void:
	var main := load("res://Scenes/World/TarmacDrive.tscn").instantiate() as Node3D
	if "--rigid" in OS.get_cmdline_user_args():
		var vehicle := main.get_node("S1E2") as DriveableVehicle
		vehicle.setup = vehicle.setup.duplicate()
		vehicle.setup.tire_contact = VehicleSetup.TireContact.CYLINDER
	root.add_child(main)
	if "--box" in OS.get_cmdline_user_args():
		var c := main.get_node("Road/Tarmac").get_child(0) as CollisionShape3D
		var box := BoxShape3D.new()
		box.size = Vector3(28, 1, 310)
		c.position = Vector3(0, -0.5, -115)
		c.shape = box
	var car := main.get_node("S1E2") as DriveableVehicle
	for i in roundi(1.8 * Engine.physics_ticks_per_second):
		await physics_frame
	car.engine_audio.stream = null
	car.enter(main.get_node("Player"))
	var start := car.position
	var start_yaw := car.rotation.y
	var peak_offset := 0.0
	root.get_node("DriveInput").load_defaults()
	var throttle := InputEventKey.new()
	throttle.physical_keycode = KEY_W
	throttle.pressed = true
	Input.parse_input_event(throttle)
	for i in 4 * Engine.physics_ticks_per_second:
		await physics_frame
		peak_offset = maxf(peak_offset, absf(car.position.x - start.x))
		if (i + 1) % (Engine.physics_ticks_per_second / 4) != 0:
			continue
		var wheel_angles := []
		for wheel in car.wheels:
			wheel_angles.append(snappedf(rad_to_deg(wheel.angle), 0.01))
		var reduced_pose_data := []
		for corner in car.reduced_corners:
			reduced_pose_data.append([snappedf(rad_to_deg(corner._heading_angle(corner.upright_pose.basis)), 0.01), snappedf(corner.constraint_error * 1000.0, 0.01), snappedf(corner.arm_angle, 0.001)])
		print("tick=", i + 1, " pos=", car.position, " yaw_deg=", rad_to_deg(car.rotation.y),
			" steer=", car.controls.steering, " wheel_target_deg=", wheel_angles,
			" reduced_toe_deg_error_mm_arm_rad=", reduced_pose_data,
			" rack_x_m=", car.reduced_corners[0].rack_position.x - car.reduced_corners[0].steering_inner.x if car.reduced_corners.size() >= 2 else 0.0)
	throttle.pressed = false
	Input.parse_input_event(throttle)
	var heading_error := absf(rad_to_deg(angle_difference(start_yaw, car.rotation.y)))
	var forward_distance := start.z - car.position.z
	print("Straight launch: ", forward_distance, " m forward, ", peak_offset,
		" m peak lateral offset, ", heading_error, " degrees final heading error")
	main.free()
	quit(0 if forward_distance > 30.0 and peak_offset < 0.5 and heading_error < 2.0 else 1)
