extends SceneTree
## Exercise the reduced front steering linkage at rest and in both directions.

func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var main := load("res://Scenes/World/TarmacDrive.tscn").instantiate() as Node3D
	root.add_child(main)
	var car := main.get_node("S1E2") as DriveableVehicle
	car.engine_audio.stream = null
	car.controls.parked = true
	for i in 240:
		await physics_frame
	for command in [0.0, 0.4, -0.4, 0.0]:
		car.controls.steering = command
		for i in 120:
			await physics_frame
		var angles := []
		var errors := []
		for i in 2:
			var corner := car.reduced_corners[i]
			angles.append(rad_to_deg(corner._heading_angle(corner.upright_pose.basis)))
			errors.append(corner.constraint_error * 1000.0)
		print("steer_command=", command, " physical_FL_FR_deg=", angles,
			" constraint_error_mm=", errors,
			" rack_left_right_m=", [car.reduced_corners[0].rack_position.x - car.reduced_corners[0].steering_inner.x,
				car.reduced_corners[1].rack_position.x - car.reduced_corners[1].steering_inner.x])
	main.free()
	quit()
