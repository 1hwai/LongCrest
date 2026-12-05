extends SceneTree
## Headless stage runner. Only sends driver inputs to the production vehicle.

const WORLD = preload("res://Scenes/World/FinlandWorld.tscn")
const CAR = preload("res://Scenes/Vehicles/S1E2.tscn")
const GRAVEL = preload("res://Assets/Vehicles/QuattroS1E2/DynamicsGravel.tres")
const ROUTE := "res://Tests/Rally/FinlandRoute.txt"
const LOOK_BACK_SEGMENTS := 4
const LOOK_FORWARD_SEGMENTS := 12

var line := PackedVector3Array()
var widths := PackedFloat32Array()
var stations := PackedFloat32Array()
var smooth_line := PackedVector3Array()
var speed_plan := PackedFloat32Array()
var segment := 0
var reverse_route := false
var gravel := false
var finland := false
var custom_setup := ""
var pace := "race"
var hz := 120
var output := "/tmp/longcrest-rally-validation"
var replay_path := ""
var suffix := ""
var aftermath := false
var steady_entry := false
var grip_scale := 1.0
var sector_only := false


func route_gate(distance: float) -> Vector3:
	for i in range(1, stations.size()):
		if stations[i] >= distance:
			return line[i - 1].lerp(line[i], inverse_lerp(stations[i - 1], stations[i], distance))
	return line[-1]


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--steady-entry":
			steady_entry = true
		elif arg.begins_with("--grip-scale="):
			grip_scale = clampf(float(arg.trim_prefix("--grip-scale=")), 0.5, 1.5)
		elif arg == "--sector":
			sector_only = true
		elif arg == "--aftermath":
			aftermath = true
		elif arg == "--reverse":
			reverse_route = true
		elif arg.begins_with("--setup="):
			custom_setup = arg.trim_prefix("--setup=")
		elif arg == "--finland":
			finland = true
		elif arg == "--gravel":
			gravel = true
		elif arg == "--60":
			hz = 60
		elif arg.begins_with("--pace="):
			pace = arg.trim_prefix("--pace=")
		elif arg.begins_with("--replay="):
			replay_path = arg.trim_prefix("--replay=")
		elif arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
		elif arg.begins_with("--suffix="):
			suffix = arg.trim_prefix("--suffix=")
	Engine.physics_ticks_per_second = hz
	call_deferred("run")


func load_route() -> void:
	var input := FileAccess.open(ROUTE, FileAccess.READ)
	if input == null:
		return
	input.get_csv_line()
	while input.get_position() < input.get_length():
		var row := input.get_csv_line()
		if row.size() != 4:
			continue
		line.append(Vector3(float(row[0]), float(row[1]), float(row[2])))
		widths.append(float(row[3]))
	if reverse_route:
		line.reverse()
		widths.reverse()
	stations.append(0.0)
	for i in range(1, line.size()):
		stations.append(stations[-1] + line[i - 1].distance_to(line[i]))
	smooth_line = line.duplicate()
	for i in range(2, line.size() - 2):
		smooth_line[i] = (line[i - 2] + 2.0 * line[i - 1] + 3.0 * line[i]
			+ 2.0 * line[i + 1] + line[i + 2]) / 9.0


func plan_speed() -> void:
	var speed_cap: float = {"recce": 23.0, "race": 33.0, "attack": 40.0, "notes": 28.0, "club": 25.5, "survey": 25.5}[pace]
	var corner_budget: float = {"recce": 3.7, "race": 5.1, "attack": 6.4, "notes": 4.2, "club": 4.1, "survey": 4.1}[pace]
	var braking_budget: float = {"recce": 4.1, "race": 5.0, "attack": 5.7, "notes": 4.6, "club": 4.4, "survey": 4.4}[pace]
	speed_plan.resize(line.size())
	speed_plan.fill(speed_cap)
	for i in range(4, line.size() - 4):
		var a := horizontal(smooth_line[i] - smooth_line[i - 4])
		var b := horizontal(smooth_line[i + 4] - smooth_line[i])
		var curvature := absf(a.signed_angle_to(b, Vector3.UP)) / maxf((a.length() + b.length()) * 0.5, 0.01)
		speed_plan[i] = minf(speed_cap, sqrt(corner_budget / maxf(curvature, 0.001)))
		if pace == "notes":
			var in_grade := (smooth_line[i].y - smooth_line[i - 4].y) / a.length()
			var out_grade := (smooth_line[i + 4].y - smooth_line[i].y) / b.length()
			var vertical_curve := absf(out_grade - in_grade) / maxf((a.length() + b.length()) * 0.5, 0.01)
			speed_plan[i] = minf(speed_plan[i], sqrt(4.2 / maxf(vertical_curve, 0.001)))
			var from_start := stations[i] if not reverse_route else stations[-1] - stations[i]
			# Reproduce the recce pace through the instrumented crest and rollover sectors.
			if from_start >= 54.0 and from_start <= 85.0 or from_start >= 285.0 and from_start <= 510.0:
				speed_plan[i] = minf(speed_plan[i], 21.0)
	if pace == "survey":
		# Sample the raw road profile at its authored station spacing. The
		# smoothed racing line removes short crests that unload the tires.
		for i in range(1, line.size() - 1):
			var incoming := line[i] - line[i - 1]
			var outgoing := line[i + 1] - line[i]
			var spacing := (incoming.length() + outgoing.length()) * 0.5
			var curvature := (outgoing.normalized() - incoming.normalized()) / spacing
			var vertical_limit := sqrt(3.0 / maxf(absf(curvature.y), 0.001))
			speed_plan[i] = minf(speed_plan[i], vertical_limit)
	for i in range(speed_plan.size() - 2, -1, -1):
		var distance := stations[i + 1] - stations[i]
		speed_plan[i] = minf(speed_plan[i], sqrt(speed_plan[i + 1] ** 2 + 2.0 * braking_budget * distance))


func horizontal(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func project(at: Vector3) -> Vector3:
	var best := INF
	var result := Vector3.ZERO
	var matched := segment
	for i in range(maxi(0, segment - LOOK_BACK_SEGMENTS), mini(line.size() - 1, segment + LOOK_FORWARD_SEGMENTS)):
		var leg := horizontal(line[i + 1] - line[i])
		var offset := horizontal(at - line[i])
		var t := clampf(offset.dot(leg) / maxf(leg.length_squared(), 0.001), 0.0, 1.0)
		var displacement := offset - leg * t
		var separation := displacement.length()
		if separation < best:
			best = separation
			matched = i
			var width := lerpf(widths[i], widths[i + 1], t)
			result = Vector3(lerpf(stations[i], stations[i + 1], t), separation, width)
	segment = matched
	return result


func steer_target(station: float, speed: float, body: DriveableVehicle) -> float:
	var lookahead := station + clampf(4.5 + speed * 0.35, 6.0, 18.0)
	var i := segment
	while i < stations.size() - 2 and stations[i + 1] < lookahead:
		i += 1
	var t := clampf(inverse_lerp(stations[i], stations[i + 1], lookahead), 0.0, 1.0)
	var to_target := horizontal(smooth_line[i].lerp(smooth_line[i + 1], t) - body.position)
	var angle := horizontal(-body.global_basis.z).signed_angle_to(to_target, Vector3.UP)
	return clampf(atan2(2.0 * 2.1892 * sin(angle), maxf(to_target.length(), 2.0)) / 0.44, -1.0, 1.0)


func drive(body: DriveableVehicle, station: float, speed: float) -> float:
	var controls := body.controls
	var target_speed := lerpf(speed_plan[segment], speed_plan[segment + 1],
		clampf(inverse_lerp(stations[segment], stations[segment + 1], station + speed * 0.26), 0, 1))
	controls.steering = steer_target(station, speed, body)
	controls.throttle = clampf((target_speed - speed) / 1.8, 0, 1)
	controls.brake = clampf((speed - target_speed - 0.4) / 2.0, 0, 1)
	if controls.shift_remaining <= 0.0 and body.engine.running:
		var gear: int = body.transmission.gear
		if body.engine.omega > 765.0 and gear < 5:
			select_gear(body, gear + 1)
		elif body.engine.omega < 345.0 and gear > 1 and controls.throttle > 0.12:
			select_gear(body, gear - 1)
	return target_speed


func select_gear(body: DriveableVehicle, gear: int) -> void:
	if gear != body.transmission.gear:
		body.transmission.gear = gear
		body.controls.shift_remaining = 0.20


func patch_normal_spread(normals: PackedVector3Array) -> float:
	if normals.is_empty():
		return 0.0
	var reference := normals[floori(normals.size() * 0.5)]
	var alignment := 1.0
	for sample in normals:
		alignment = minf(alignment, reference.dot(sample))
	return rad_to_deg(acos(clampf(alignment, -1.0, 1.0)))


func run() -> void:
	if ((steady_entry or sector_only) and reverse_route) or (steady_entry and not replay_path.is_empty()):
		push_error("Sector trials require the forward route; steady entry cannot use replay")
		quit(1)
		return
	if pace not in ["recce", "race", "attack", "notes", "club", "survey"]:
		push_error("Unknown pace")
		quit(1)
		return
	load_route()
	if line.size() < 10:
		push_error("The rally line is missing or too short")
		quit(1)
		return
	plan_speed()
	DirAccess.make_dir_recursive_absolute(output)
	var tag := "%s_%s_%s_%d%s" % ["finland" if finland else ("gravel" if gravel else "fixed"),
		"reverse" if reverse_route else "forward", pace, hz, suffix]
	var trace := FileAccess.open(output.path_join(tag + ".csv"), FileAccess.WRITE)
	if trace == null:
		quit(1)
		return
	var columns := "tick,time_s,station_m,x,y,z,speed_m_s,target_m_s,cross_track_m,half_width_m,steer,throttle,brake,gear,ay_m_s2,roll_deg,up_dot,road_wheels,grounded_wheels,chassis_contact,peak_load_N,peak_damper_N,event,lateral_accel_m_s2,review_sector,chassis_shape,chassis_impulse_Ns"
	for corner in ["FL","FR","RL","RR"]:
		for field in ["grounded","compression_m","load_N","damper_N","spring_N","bump_N","axial_N","normal_x","normal_y","normal_z","slip","surface_compression_m",
				"fx_N","fy_N","usage","normal_tilt_deg","patch_load_sum_N","patch_load_max_N","patch_half_length_m","patch_normal_spread_deg"]:
			columns += ",%s_%s" % [corner, field]
	trace.store_line(columns)
	var playback: FileAccess
	if not replay_path.is_empty():
		playback = FileAccess.open(replay_path, FileAccess.READ)
		if playback == null:
			quit(1)
			return
		playback.get_csv_line()
	var world: Node3D = WORLD.instantiate()
	if "--rigid-gravel" in OS.get_cmdline_user_args():
		world.set("gravel_stiffness", 0.0)
	if "--elastic-gravel" in OS.get_cmdline_user_args():
		world.set("gravel_damping", 0.0)
	root.add_child(world)
	var car: DriveableVehicle = CAR.instantiate()
	if not custom_setup.is_empty():
		car.setup = load(custom_setup) as VehicleSetup
		if car.setup == null:
			car.free()
			quit(1)
			return
	elif finland:
		car.setup = preload("res://Assets/Vehicles/QuattroS1E2/DynamicsFinland.tres")
	elif gravel:
		car.setup = GRAVEL
	var heading := horizontal(line[3] - line[0])
	if grip_scale != 1.0:
		car.setup = car.setup.duplicate()
		car.setup.friction *= grip_scale
	car.position = line[0] + Vector3.UP * 0.08
	var entry := route_gate(695.0)
	var exit := route_gate(720.0)
	var entry_direction := horizontal(route_gate(696.0) - route_gate(694.0)).normalized()
	var exit_direction := horizontal(route_gate(721.0) - route_gate(719.0)).normalized()
	if steady_entry:
		car.position = entry + Vector3.UP * 0.08
		heading = entry_direction
		while segment + 1 < stations.size() - 1 and stations[segment + 1] < 695.0:
			segment += 1
	car.rotation.y = atan2(-heading.x, -heading.z)
	car.max_contacts_reported = 16
	car.contact_monitor = true
	car.capture_chassis_contacts = true
	world.add_child(car)
	car.engine.toggle()
	for i in roundi(1.5 * hz):
		await physics_frame
	car.controls.parked = false
	if steady_entry:
		car.transmission.gear = 2
		car.linear_velocity = (route_gate(696.0) - route_gate(694.0)).normalized() * 13.0
		car.engine.omega = car.linear_velocity.length() / car.setup.radius * car.transmission.ratio(car.setup)
		for wheel in car.wheels:
			wheel.omega = car.linear_velocity.length() / car.setup.radius
	var previous_v := car.linear_velocity
	var sector_entered := steady_entry
	var sector_exited := false
	var result := "timeout"
	var top_speed := 0.0
	var max_progress := 0.0
	var max_roll := 0.0
	var peak_accel := 0.0
	var body_ticks := 0
	var air_ticks := 0
	var offroad_ticks := 0
	var splits := []
	var events: Array[Dictionary] = []
	var previous_events := 0
	var replay_error := 0.0
	var timer := 0.0
	var full_throttle_ticks := 0
	var stopped := 0
	var terminal_tick := -1
	var terminal_progress := 0.0
	for tick in 300 * hz:
		await physics_frame
		if terminal_tick >= 0 and tick >= terminal_tick + 3 * hz:
			break
		timer = float(tick) / hz
		var pos := car.position
		var projection := project(pos)
		var station := projection.x
		max_progress = maxf(max_progress, station)
		var speed := car.linear_velocity.length()
		top_speed = maxf(top_speed, speed)
		var accel := (car.linear_velocity - previous_v) * hz
		var ay := accel.y
		previous_v = car.linear_velocity
		if not reverse_route and horizontal(pos - entry).length() < 12.0 and (pos - entry).dot(entry_direction) >= 0.0:
			sector_entered = true
		if sector_entered and (pos - exit).dot(exit_direction) >= 0.0:
			sector_exited = true
		peak_accel = maxf(peak_accel, absf(ay))
		var roll := rad_to_deg(car.rotation.z)
		max_roll = maxf(max_roll, absf(roll))
		var grounded := 0
		var on_road := 0
		var load_peak := 0.0
		var damper_peak := 0.0
		for wheel in car.wheels:
			grounded += int(wheel.grounded)
			load_peak = maxf(load_peak,wheel.load)
			damper_peak = maxf(damper_peak,absf(wheel.damper_force))
			if wheel.grounded and wheel.surface_body != null and str(wheel.surface_body.get_path()).contains("/Road/"):
				on_road += 1
		var hull := not car.get_colliding_bodies().is_empty()
		var up := car.global_basis.y.dot(Vector3.UP)
		var departure := grounded > 0 and on_road == 0
		body_ticks += int(hull)
		offroad_ticks += int(departure)
		air_ticks += int(grounded == 0)
		var flags := int(departure) | (int(hull) << 1) | (int(up < 0.0) << 2) | (int(grounded == 0) << 3)
		var onset := flags & ~previous_events
		if onset != 0 and events.size() < 60:
			events.append({"t":timer,"station_m":station,"event":onset,"speed":speed,
				"x":pos.x,"y":pos.y,"z":pos.z})
		previous_events = flags
		if station >= 500.0 * (splits.size() + 1):
			splits.append(timer)

		var target := 0.0
		if terminal_tick >= 0:
			car.controls.steering = 0.0
			car.controls.throttle = 0.0
			car.controls.brake = 0.0
		elif playback != null:
			if playback.get_position() >= playback.get_length():
				result = "replayed"
				break
			var row := playback.get_csv_line()
			if row.size() < 23 or int(row[0]) != tick:
				result = "invalid replay"
				break
			replay_error = maxf(replay_error,pos.distance_to(Vector3(float(row[3]),float(row[4]),float(row[5]))))
			car.controls.steering = float(row[10])
			car.controls.throttle = float(row[11])
			car.controls.brake = float(row[12])
			select_gear(car,int(row[13]))
			target = float(row[7])
		elif steady_entry:
			car.controls.steering = steer_target(station, speed, car)
			car.controls.throttle = 0.15
			car.controls.brake = 0.0
			target = 13.0
		else:
			target = drive(car, station, speed)
		full_throttle_ticks += int(car.controls.throttle >= 0.99)
		var sample: Array = [tick,timer,station,pos.x,pos.y,pos.z,speed,target,
			projection.y,projection.z,car.controls.steering,car.controls.throttle,car.controls.brake,
			car.transmission.gear,ay,roll,up,on_road,grounded,int(hull),load_peak,damper_peak,onset,accel.dot(car.global_basis.x),int(sector_entered and not sector_exited),
			car.strongest_chassis_contact,car.strongest_chassis_impulse]
		for wheel in car.wheels:
			var patch_peak := 0.0
			var patch_sum := 0.0
			for cell_load in wheel.patch_sample_loads:
				patch_peak = maxf(patch_peak, cell_load)
				patch_sum += cell_load
			sample.append_array([int(wheel.grounded),wheel.compression,wheel.load,wheel.damper_force,
				wheel.spring_force,wheel.bump_force,wheel.suspension_force,
				wheel.normal.x,wheel.normal.y,wheel.normal.z,wheel.slip,wheel.surface_compression,
				wheel.fx,wheel.fy,wheel.usage,rad_to_deg(acos(clampf(wheel.normal.y, -1.0, 1.0))),
				patch_sum,patch_peak,
				wheel.patch_half_length,patch_normal_spread(wheel.patch_normals)])
		trace.store_csv_line(PackedStringArray(sample))
		if not pos.is_finite() or not car.linear_velocity.is_finite():
			result = "non-finite"
			break
		if terminal_tick >= 0:
			continue
		if (steady_entry or sector_only) and sector_exited:
			result = "sector finished"
			break
		if station >= stations[-1] - 5.0 and projection.y <= projection.z:
			result = "finished"
			break
		if up < 0.0 or pos.y < line[segment].y - 4.0:
			result = "rollover" if up < 0.0 else "drop"
			if aftermath:
				terminal_tick = tick
				terminal_progress = station
				continue
			break
		if projection.y > projection.z + 5.0:
			result = "off course"
			break
		stopped = stopped + 1 if speed < 0.3 else 0
		if stopped > 7 * hz:
			result = "stalled"
			break
	trace.close()
	var stats := {"test":tag,"result":result,"time_s":timer,"progress_m":terminal_progress if terminal_tick >= 0 else max_progress,"route_m":stations[-1],
		"top_kmh":top_speed * 3.6,"peak_roll_deg":max_roll,"peak_vertical_m_s2":peak_accel,
		"chassis_contact_s":float(body_ticks)/hz,"offroad_s":float(offroad_ticks)/hz,
		"air_s":float(air_ticks)/hz,"full_throttle_s":float(full_throttle_ticks)/hz,
		"splits":splits,"events":events,"terminal_time_s":float(terminal_tick)/hz if terminal_tick >= 0 else timer,"replay_max_position_error_m":replay_error}
	var summary := FileAccess.open(output.path_join(tag + ".json"), FileAccess.WRITE)
	summary.store_string(JSON.stringify(stats, "\t"))
	summary.close()
	print(JSON.stringify(stats))
	world.queue_free()
	for i in 3:
		await physics_frame
	quit(0 if result in ["finished","sector finished","replayed","off course","rollover","drop","stalled","timeout"] else 1)
