extends "res://Tests/Rally/StageValidation.gd"
## Sample authored road and roadside height independently on world-vertical rays.

func run() -> void:
	load_route()
	if stations.size() < 3:
		quit(1)
		return
	var world := WORLD.instantiate()
	root.add_child(world)
	await physics_frame
	await physics_frame
	var road_exclusions := _body_rids(world.get_node("Road"))
	var terrain_exclusions := _body_rids(world.get_node("Terrain"))
	var space := root.world_3d.direct_space_state
	var rows := []
	var width_index := 0
	for meter in range(694, 722):
		var at := route_gate(float(meter))
		var forward := horizontal(route_gate(meter + 0.5) - route_gate(meter - 0.5)).normalized()
		var right := forward.cross(Vector3.UP)
		while width_index + 1 < stations.size() and stations[width_index + 1] < meter:
			width_index += 1
		var shoulder := widths[width_index] + 1.5
		rows.append([meter, _height(space, at, terrain_exclusions),
			_height(space, at - right * 0.7675, terrain_exclusions),
			_height(space, at + right * 0.7675, terrain_exclusions),
			_height(space, at - right * shoulder, road_exclusions),
			_height(space, at + right * shoulder, road_exclusions)])
	print("station_m,road_y_m,left_wheel_y_m,right_wheel_y_m,left_roadside_y_m,right_roadside_y_m")
	for row in rows:
		print(",".join(PackedStringArray(row)))
	quit(0)


func _body_rids(branch: Node) -> Array[RID]:
	var result: Array[RID] = []
	for body in branch.find_children("*", "StaticBody3D", true, false):
		result.append(body.get_rid())
	return result


func _height(space: PhysicsDirectSpaceState3D, at: Vector3, exclusions: Array[RID]) -> float:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 8.0,
		at - Vector3.UP * 8.0, 1, exclusions)
	var hit := space.intersect_ray(ray)
	return NAN if hit.is_empty() else (hit.position as Vector3).y
