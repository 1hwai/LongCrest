extends RefCounted
## Articulates the GLB's existing parts using its authored rest pose.

var arm_inner_a: Vector3
var arm_inner_b: Vector3
var pivot: Vector3
var pivot_axis: Vector3
var rest_ball: Vector3
var ball_in_upright: Vector3
var rest_upright_pose: Transform3D
var arm_parts: Dictionary[Node3D, Transform3D] = {}
var strut_lower: Vector3
var strut_upper: Vector3
var lower_in_upright: Vector3
var strut_parts: Dictionary[Node3D, Transform3D] = {}
var upper_parts: Array[Node3D] = []
var shaft: Node3D
var shaft_pose: Transform3D
var shaft_inner: Vector3
var shaft_outer: Vector3
var shaft_outer_local: Vector3
var steering_link: Node3D
var steering_pose: Transform3D
var steering_inner: Vector3
var steering_outer: Vector3
var steering_outer_local: Vector3
var chassis: Node3D
var arm_tip: Vector3
var steering_anchor: Vector3


func configure(car: Node3D, model: Node3D, upright: Node3D, corner: String) -> void:
	chassis = car
	arm_inner_a = _point(model, "Wishbone_InboardBushing_%s_A" % corner)
	arm_inner_b = _point(model, "Wishbone_InboardBushing_%s_B" % corner)
	pivot = (arm_inner_a + arm_inner_b) * 0.5
	pivot_axis = arm_inner_a.direction_to(arm_inner_b)
	rest_ball = _point(model, "Lower_BallJoint_" + corner)
	rest_upright_pose = chassis.global_transform.affine_inverse() * upright.global_transform
	ball_in_upright = rest_upright_pose.affine_inverse() * rest_ball
	for name_pattern in ["Wishbone_FrontLeg_", "Wishbone_RearLeg_", "Wishbone_Bridge_"]:
		var part := _node(model, name_pattern + corner)
		arm_parts[part] = chassis.global_transform.affine_inverse() * part.global_transform

	var strut := _node(model, "Strut_Assembly_" + corner)
	strut_lower = chassis.to_local(strut.global_position)
	strut_upper = _point(strut, "Strut_TowerWasher_" + corner)
	lower_in_upright = rest_upright_pose.affine_inverse() * strut_lower
	for child in strut.get_children():
		var part := child as Node3D
		strut_parts[part] = chassis.global_transform.affine_inverse() * part.global_transform
		if part.name.begins_with("Strut_Tower") or part.name.begins_with("Spring_Upper") or part.name.begins_with("Strut_Chrome"):
			upper_parts.append(part)

	shaft = _node(model, "HalfShaft_" + corner)
	shaft_pose = chassis.global_transform.affine_inverse() * shaft.global_transform
	shaft_inner = _point(model, "CV_Boot_Inboard_" + corner)
	shaft_outer = _point(upright, "CV_Boot_Outboard_" + corner)
	shaft_outer_local = rest_upright_pose.affine_inverse() * shaft_outer
	var link_prefix := "TieRod_" if corner.begins_with("F") else "ToeControlLink_"
	steering_link = _node(model, link_prefix + corner)
	steering_pose = chassis.global_transform.affine_inverse() * steering_link.global_transform
	steering_outer = _point(upright, "TieRodEnd_Ball_" + corner)
	steering_outer_local = rest_upright_pose.affine_inverse() * steering_outer
	# The GLB link origin is its midpoint. Its inner pivot is not a separate node.
	steering_inner = 2.0 * steering_pose.origin - steering_outer


func articulate(upright_pose: Transform3D, physical_arm = null, physical_toe_link = null, rack_position = null) -> void:
	var target := upright_pose * ball_in_upright
	var radial := (rest_ball - pivot).slide(pivot_axis)
	var target_radial := (target - pivot).slide(pivot_axis)
	# Use the nearest point on the arm's arc. Contact and the visible hub
	# continue to use the same center until physics can solve the linkage.
	var angle := radial.signed_angle_to(target_radial, pivot_axis)
	var rotation := Basis(pivot_axis, angle)
	var arm_pose := Transform3D(rotation, pivot - rotation * pivot)
	if physical_arm != null:
		arm_pose = physical_arm
	arm_tip = arm_pose * rest_ball
	for part in arm_parts:
		part.global_transform = chassis.global_transform * arm_pose * arm_parts[part]

	var lower := upright_pose * lower_in_upright
	var strut_rotation := _rotation(strut_upper - strut_lower, strut_upper - lower)
	for part in strut_parts:
		var at_top := part in upper_parts
		var anchor := strut_upper if at_top else strut_lower
		var moved := strut_upper if at_top else lower
		var pose := Transform3D(strut_rotation, moved - strut_rotation * anchor)
		part.global_transform = chassis.global_transform * pose * strut_parts[part]

	_move_link(shaft, shaft_pose, shaft_inner, shaft_outer, upright_pose * shaft_outer_local)
	steering_anchor = steering_inner if rack_position == null else rack_position
	if physical_toe_link != null:
		steering_link.global_transform = chassis.global_transform * physical_toe_link * steering_pose
	else:
		_move_link(steering_link, steering_pose, steering_inner, steering_outer, upright_pose * steering_outer_local)


func _move_link(part: Node3D, rest: Transform3D, inner: Vector3, outer: Vector3, new_outer: Vector3) -> void:
	var before := outer - inner
	var after := new_outer - inner
	var direction := before.normalized()
	var stretch := after.length() / before.length() - 1.0
	var scale_along_link := Basis(
		Vector3.RIGHT + direction * (direction.x * stretch),
		Vector3.UP + direction * (direction.y * stretch),
		Vector3.BACK + direction * (direction.z * stretch)
	)
	var basis := _rotation(before, after) * scale_along_link
	part.global_transform = chassis.global_transform * Transform3D(basis, inner - basis * inner) * rest


func _rotation(from: Vector3, to: Vector3) -> Basis:
	return Basis(Quaternion(from.normalized(), to.normalized()))


func _point(root: Node3D, part_name: String) -> Vector3:
	return chassis.to_local(_node(root, part_name).global_position)


func _node(root: Node3D, part_name: String) -> Node3D:
	return root.find_child(part_name, true, false) as Node3D
