extends Node3D


func _ready() -> void:
	_surface(Vector3(0, -0.5, 0), Vector3(160, 1, 160))
	_surface(Vector3(11, 0.58, -3), Vector3(5, 0.2, 10), -0.10)
	_surface(Vector3(0, -0.01, -10), Vector3(4, 0.16, 0.65))
	# A marked 12 m radius path, open to both turning directions.
	var markers := ImmediateMesh.new()
	markers.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i in range(65):
		var angle := TAU * i / 64.0
		markers.surface_add_vertex(Vector3(25 + 12 * cos(angle), 0.015, 12 * sin(angle)))
	markers.surface_end()
	var path := MeshInstance3D.new()
	path.mesh = markers
	add_child(path)


func _surface(at: Vector3, size: Vector3, pitch := 0.0) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.rotation.x = pitch
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.add_child(collision)
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	body.add_child(visual)
	add_child(body)
