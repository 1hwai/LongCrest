extends SceneTree

const SCENE := preload("res://Scenes/Vehicles/S1E2.tscn")
const SETUPS := [
	preload("res://Assets/Vehicles/QuattroS1E2/Dynamics.tres"),
	preload("res://Assets/Vehicles/QuattroS1E2/DynamicsGravel.tres"),
	preload("res://Assets/Vehicles/QuattroS1E2/DynamicsFinland.tres"),
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var good := true
	for configuration in SETUPS:
		var car: DriveableVehicle = SCENE.instantiate()
		car.setup = configuration
		car.freeze = true
		root.add_child(car)
		var max_hub_error := 0.0
		var max_arm_error := 0.0
		var max_joint_gap := 0.0
		var max_tie_error := 0.0
		var max_constraint_error := 0.0
		for index in car.wheels.size():
			var wheel := car.wheels[index]
			var rig := car.suspension_visuals[index]
			var upright := car.uprights[index]
			var rest_pose := rig.rest_upright_pose
			rig.articulate(rest_pose)
			good = good and rig.arm_tip.distance_to(rig.rest_ball) < 0.0001
			for roll in [0.0, PI]:
				car.rotation.z = roll
				for step in 11:
					wheel.hub = car.reduced_corners[index].hub_rest + Vector3(0.0, (step / 10.0 - 0.5) * 0.20, 0.0)
					for steer in [-0.5, 0.0, 0.5]:
						car.steering.step(steer, car.setup, car.wheels, 1.0 / 120.0)
						var rack_x := 0.0
						if car.reduced_corners.size() >= 2:
							rack_x = (car.reduced_corners[0].rack_travel_for(car.wheels[0].angle)
								+ car.reduced_corners[1].rack_travel_for(car.wheels[1].angle)) * 0.5
						car.reduced_corners[index].solve_hub_height(wheel.hub.y, rack_x if index < 2 else 0.0)
						car._process(0.0)
						var pose := car.reduced_corners[index].upright_pose
						var ball := pose * rig.ball_in_upright
						for pivot: Vector3 in [rig.arm_inner_a, rig.arm_inner_b]:
							var error := absf(pivot.distance_to(rig.arm_tip) - pivot.distance_to(rig.rest_ball))
							max_arm_error = maxf(max_arm_error, error)
						max_joint_gap = maxf(max_joint_gap, rig.arm_tip.distance_to(ball))
						var outer := pose * rig.steering_outer_local
						max_tie_error = maxf(max_tie_error, absf(car.reduced_corners[index].rack_position.distance_to(outer) - car.reduced_corners[index].steering_length))
						max_constraint_error = maxf(max_constraint_error, car.reduced_corners[index].constraint_error)
						var visual_hub := car.to_local(car.spins[index].global_position)
						max_hub_error = maxf(max_hub_error, visual_hub.distance_to(wheel.hub))
						wheel.spin += 0.7
						car._process(0.0)
						good = good and upright.global_transform.is_equal_approx(car.global_transform * pose)
						good = good and pose.is_finite() and visual_hub.is_finite()
		print("%s arm error %.4f mm, arm-to-ball gap %.4f mm, tie-rod error %.4f mm, solver error %.4f mm, visual hub deviation %.1f mm" % [
			configuration.resource_path.get_file(), max_arm_error * 1000.0,
			max_joint_gap * 1000.0, max_tie_error * 1000.0, max_constraint_error * 1000.0, max_hub_error * 1000.0,
		])
		good = good and max_arm_error < 0.0001 and max_joint_gap < 0.0001 and max_tie_error < 0.0001
		good = good and max_constraint_error < 0.0001 and max_hub_error < 0.0001
		car.free()
	quit(0 if good else 1)
