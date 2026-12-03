extends SceneTree

var guide_path := "/tmp/longcrest-rally-validation/guide.csv"
var route_path := "/tmp/longcrest-rally-validation/route.csv"

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--guide="):
			guide_path = arg.trim_prefix("--guide=")
		elif arg.begins_with("--route="):
			route_path = arg.trim_prefix("--route=")
	call_deferred("run")

func road_hit(state: PhysicsDirectSpaceState3D, at: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 12, at - Vector3.UP * 12, 1)
	var hit := state.intersect_ray(ray)
	if not hit.is_empty() and str(hit.collider.get_path()).contains("/Road/"):
		return hit
	return {}

func run() -> void:
	var terrain: Node3D = load("res://Scenes/World/FinlandWorld.tscn").instantiate()
	root.add_child(terrain)
	await physics_frame
	var guide := PackedVector3Array()
	for line in FileAccess.get_file_as_string(guide_path).split("\n", false):
		var p := line.split_floats(",")
		guide.append(Vector3(p[0],p[1],p[2]))
	if guide.size() < 2:
		push_error("Route scan needs at least two guide points")
		quit(1)
		return
	var route := FileAccess.open(route_path, FileAccess.WRITE)
	if route == null:
		quit(1)
		return
	route.store_line("x,y,z,half_width")
	var state := terrain.get_world_3d().direct_space_state
	var last := Vector3.INF
	var travelled := 0.0
	var count := 0
	var stop := false
	for i in guide.size()-1:
		var delta := guide[i+1] - guide[i]
		var side := delta.slide(Vector3.UP).normalized().cross(Vector3.UP)
		var steps := maxi(1,roundi(delta.length()/3.0))
		for k in steps:
			var at := guide[i].lerp(guide[i+1],float(k)/steps)
			var hits: Array[Vector3] = []
			var best: Array[Vector3] = []
			var best_score := INF
			for j in 98:
				var hit := road_hit(state,at + side * (j-48)*0.25) if j < 97 else {}
				if not hit.is_empty():
					hits.append(hit.position)
					continue
				if hits.size() >= 5:
					var middle := (hits[0]+hits[-1])*0.5
					var score := middle.distance_to(at)
					if last.is_finite():
						score += middle.distance_to(last) * 0.8
					if score < best_score:
						best_score = score
						best = hits.duplicate()
				hits.clear()
			if best.is_empty():
				stop = true
				break
			var center := (best[0]+best[-1])*0.5
			if last.is_finite() and center.distance_to(last)>8.0:
				stop = true
				break
			var mid_hit := road_hit(state,center)
			if mid_hit.is_empty():
				stop = true
				break
			center = mid_hit.position
			if last.is_finite():
				travelled += center.distance_to(last)
			count += 1
			last=center
			route.store_line("%0.5f,%0.5f,%0.5f,%0.3f" % [center.x,center.y,center.z,best[0].distance_to(best[-1])*0.5])
		if stop:
			break
	route.close()
	print("Road center stations=",count," coverage=",travelled," final=",last," gap=",stop)
	quit(0 if travelled>=1000.0 else 1)
