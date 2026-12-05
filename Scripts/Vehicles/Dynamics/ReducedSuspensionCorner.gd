class_name ReducedSuspensionCorner
extends RefCounted
## Solves the rigid suspension geometry in a small set of coordinates.
## Links are massless kinematic members; only their solved poses are rendered.

var car
var rig: RefCounted
var wheel: DynamicsWheel
var index := 0
var pivot := Vector3.ZERO
var pivot_axis := Vector3.RIGHT
var rest_ball := Vector3.ZERO
var ball_in_upright := Vector3.ZERO
var rest_basis := Basis.IDENTITY
var rest_upright_origin := Vector3.ZERO
var hub_in_upright := Vector3.ZERO
var lower_in_upright := Vector3.ZERO
var strut_axis_local := Vector3.UP
var steering_axis_local := Vector3.UP
var strut_ref_local := Vector3.RIGHT
var steering_inner := Vector3.ZERO
var steering_outer_local := Vector3.ZERO
var steering_length := 0.0
var tower := Vector3.ZERO
var hub_rest := Vector3.ZERO
var arm_angle := 0.0
var local_rotation := Vector3.ZERO
var upright_pose := Transform3D.IDENTITY
var arm_pose := Transform3D.IDENTITY
var rack_position := Vector3.ZERO
var constraint_error := 0.0
var constraint_components := PackedFloat64Array()
var target_height_error := 0.0
var solve_failed := false


func configure(body, visual, wheel_sample: DynamicsWheel, wheel_index: int, rest_hub: Vector3) -> void:
	car = body
	rig = visual
	wheel = wheel_sample
	index = wheel_index
	pivot = visual.pivot
	pivot_axis = visual.pivot_axis.normalized()
	rest_ball = visual.rest_ball
	ball_in_upright = visual.ball_in_upright
	rest_basis = visual.rest_upright_pose.basis.orthonormalized()
	rest_upright_origin = visual.rest_upright_pose.origin
	hub_rest = rest_hub
	hub_in_upright = rest_basis.inverse() * (rest_hub - rest_upright_origin)
	lower_in_upright = visual.lower_in_upright
	tower = visual.strut_upper
	var rest_lower := rest_upright_origin + rest_basis * lower_in_upright
	strut_axis_local = (rest_basis.inverse() * (tower - rest_lower).normalized()).normalized()
	steering_axis_local = (rest_basis.inverse() * (tower - rest_ball).normalized()).normalized()
	strut_ref_local = rest_basis.inverse() * Vector3.RIGHT
	steering_inner = visual.steering_inner
	steering_outer_local = visual.steering_outer_local
	steering_length = steering_inner.distance_to(visual.steering_outer)
	upright_pose = visual.rest_upright_pose
	arm_pose = Transform3D(Basis.IDENTITY, Vector3.ZERO)
	rack_position = steering_inner


func rack_travel_for(angle: float) -> float:
	var rest_outer := rest_upright_origin + rest_basis * steering_outer_local
	var outer := rest_ball + (rest_outer - rest_ball).rotated(
		(rest_basis * steering_axis_local).normalized(), angle
	)
	var lateral := outer - steering_inner
	var x_sign := signf(outer.x - steering_inner.x)
	return lateral.x - x_sign * sqrt(maxf(0.0, steering_length * steering_length - lateral.y * lateral.y - lateral.z * lateral.z))


func reset() -> void:
	arm_angle = 0.0
	local_rotation = Vector3.ZERO
	upright_pose = Transform3D(rest_basis, rest_upright_origin)
	arm_pose = Transform3D(Basis.IDENTITY, Vector3.ZERO)
	rack_position = steering_inner
	constraint_error = 0.0
	target_height_error = 0.0
	solve_failed = false


func sample(state: PhysicsDirectBodyState3D, rack_x: float) -> void:
	wheel.sample(state, car.setup, index)
	solve_hub_height(wheel.hub.y, rack_x)


func solve_hub_height(target_y: float, rack_x: float) -> void:
	var previous_arm_angle := arm_angle
	var previous_rotation := local_rotation
	var previous_pose := upright_pose
	var previous_arm_pose := arm_pose
	var previous_hub := wheel.hub
	var previous_angle := wheel.angle
	var previous_rack_position := rack_position
	var x := PackedFloat64Array([arm_angle, local_rotation.x, local_rotation.y, local_rotation.z])
	var converged := false
	for iteration in 10:
		var residual := _residual(x, target_y, rack_x)
		var error := _norm(residual)
		if error < 0.00002:
			converged = true
			break
		var jacobian := _jacobian(x, target_y, rack_x, residual)
		var rhs := PackedFloat64Array()
		for value in residual:
			rhs.append(-value)
		var correction := _solve_linear(jacobian, rhs)
		if correction.is_empty():
			break
		var scale := 1.0
		var accepted := false
		for line_search in 8:
			var candidate := x.duplicate()
			for column in 4:
				candidate[column] += correction[column] * scale
			candidate[0] = clampf(candidate[0], -1.2, 1.2)
			for component in range(1, 4):
				candidate[component] = clampf(candidate[component], -0.9, 0.9)
			if _norm(_residual(candidate, target_y, rack_x)) < error:
				x = candidate
				accepted = true
				break
			scale *= 0.5
		if not accepted:
			break
	arm_angle = x[0]
	local_rotation = Vector3(x[1], x[2], x[3])
	var result := _pose(x)
	var candidate_components := _residual(x, target_y, rack_x)
	var candidate_error := _norm(candidate_components)
	converged = candidate_error <= 0.0001
	if not converged:
		arm_angle = previous_arm_angle
		local_rotation = previous_rotation
		upright_pose = previous_pose
		arm_pose = previous_arm_pose
		wheel.hub = previous_hub
		wheel.angle = previous_angle
		rack_position = previous_rack_position
		var held_residual := _residual(PackedFloat64Array([arm_angle, local_rotation.x,
			local_rotation.y, local_rotation.z]), wheel.hub.y,
			previous_rack_position.x - steering_inner.x if index < 2 else 0.0)
		constraint_error = _norm(PackedFloat64Array([held_residual[0], held_residual[1], held_residual[2]]))
		constraint_components = PackedFloat64Array([0.0, 0.0, 0.0, target_y - wheel.hub.y])
		target_height_error = target_y - wheel.hub.y
		solve_failed = true
		return
	upright_pose = result.pose
	arm_pose = result.arm
	constraint_components = candidate_components
	constraint_error = _norm(PackedFloat64Array([candidate_components[0], candidate_components[1], candidate_components[2]]))
	wheel.hub = result.hub
	wheel.position.x = result.hub.x
	wheel.position.z = result.hub.z
	target_height_error = target_y - wheel.hub.y
	solve_failed = false
	wheel.angle = _heading_angle(upright_pose.basis)
	var rack_delta := Vector3(rack_x, 0.0, 0.0) if index < 2 else Vector3.ZERO
	rack_position = steering_inner + rack_delta


func _pose(x: PackedFloat64Array) -> Dictionary:
	var arm_rotation := Basis(pivot_axis, x[0])
	var ball := pivot + arm_rotation * (rest_ball - pivot)
	var relative_rotation := Basis.from_euler(Vector3(x[1], x[2], x[3]))
	var basis := (rest_basis * relative_rotation).orthonormalized()
	var origin := ball - basis * ball_in_upright
	var pose := Transform3D(basis, origin)
	var arm := Transform3D(arm_rotation, pivot - arm_rotation * pivot)
	return {"pose": pose, "arm": arm, "hub": pose * hub_in_upright}


func _residual(x: PackedFloat64Array, target_y: float, rack_x: float) -> PackedFloat64Array:
	var solved := _pose(x)
	var pose: Transform3D = solved.pose
	var basis := pose.basis
	var lower := pose * lower_in_upright
	var axis := (basis * strut_axis_local).normalized()
	var reference := (basis * strut_ref_local).slide(axis).normalized()
	if reference.length_squared() < 0.5:
		reference = Vector3.FORWARD.slide(axis).normalized()
	var second := axis.cross(reference).normalized()
	var strut_line := tower - lower
	var outer := pose * steering_outer_local
	var inner := steering_inner + (Vector3(rack_x, 0.0, 0.0) if index < 2 else Vector3.ZERO)
	var residual := PackedFloat64Array()
	residual.append(strut_line.dot(reference))
	residual.append(strut_line.dot(second))
	residual.append(inner.distance_to(outer) - steering_length)
	residual.append((solved.hub as Vector3).y - target_y)
	return residual


func _jacobian(x: PackedFloat64Array, target_y: float, rack_x: float, baseline: PackedFloat64Array) -> Array[PackedFloat64Array]:
	var result: Array[PackedFloat64Array] = []
	for row in 4:
		result.append(PackedFloat64Array())
		for column in 4:
			result[row].append(0.0)
	const EPS := 0.00001
	for column in 4:
		var perturbed := x.duplicate()
		perturbed[column] += EPS
		var value := _residual(perturbed, target_y, rack_x)
		for row in 4:
			result[row][column] = (value[row] - baseline[row]) / EPS
	return result


func _solve_linear(matrix: Array[PackedFloat64Array], rhs: PackedFloat64Array) -> PackedFloat64Array:
	var a: Array[PackedFloat64Array] = []
	for row in 4:
		a.append(matrix[row].duplicate())
		a[row].append(rhs[row])
	for column in 4:
		var pivot_row := column
		for row in range(column + 1, 4):
			if absf(a[row][column]) > absf(a[pivot_row][column]):
				pivot_row = row
		if absf(a[pivot_row][column]) < 1.0e-9:
			return PackedFloat64Array()
		var temporary := a[column]
		a[column] = a[pivot_row]
		a[pivot_row] = temporary
		var divisor := a[column][column]
		for entry in 5:
			a[column][entry] /= divisor
		for row in 4:
			if row == column:
				continue
			var factor := a[row][column]
			for entry in 5:
				a[row][entry] -= factor * a[column][entry]
	var result := PackedFloat64Array()
	for row in 4:
		result.append(a[row][4])
	return result


func _norm(values: PackedFloat64Array) -> float:
	var total := 0.0
	for value in values:
		total += value * value
	return sqrt(total)


func _heading_angle(basis: Basis) -> float:
	var reference := Vector3.FORWARD
	var forward := basis * (rest_basis.inverse() * Vector3.FORWARD)
	reference.y = 0.0
	forward.y = 0.0
	reference = reference.normalized()
	forward = forward.normalized()
	return atan2(reference.cross(forward).y, reference.dot(forward))
