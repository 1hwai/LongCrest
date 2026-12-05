extends Node3D

const HALF_WIDTH := 14.0
const BUMP_START := -70.0
const BUMP_LENGTH := 0.75
const BUMP_HEIGHT := 0.03


func _ready() -> void:
	var stations := PackedVector2Array([Vector2(40.0, 0), Vector2(BUMP_START, 0)])
	for segment in range(1, 33):
		var t := segment / 32.0
		var height := BUMP_HEIGHT * 0.5 * (1.0 - cos(TAU * t))
		stations.append(Vector2(BUMP_START - BUMP_LENGTH * t, height))
	stations.append(Vector2(-270.0, 0))

	var visual := SurfaceTool.new()
	visual.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	for index in range(stations.size() - 1):
		var entry := stations[index]
		var exit := stations[index + 1]
		var a := Vector3(-HALF_WIDTH, entry.y, entry.x)
		var b := Vector3(HALF_WIDTH, entry.y, entry.x)
		var c := Vector3(HALF_WIDTH, exit.y, exit.x)
		var d := Vector3(-HALF_WIDTH, exit.y, exit.x)
		faces.append_array(PackedVector3Array([a, c, b, a, d, c]))
	for vertex in faces:
		visual.add_vertex(vertex)
	visual.generate_normals()
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color(0.22, 0.23, 0.25)
	asphalt.roughness = 0.95
	visual.set_material(asphalt)

	var road := StaticBody3D.new()
	road.name = "Tarmac"
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	road.add_child(collision)
	var surface := MeshInstance3D.new()
	surface.mesh = visual.commit()
	road.add_child(surface)
	add_child(road)

	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.92, 0.72, 0.23)
	# Paint alongside the bump, where it cannot cover the raised surface.
	for x in [-HALF_WIDTH + 0.35, HALF_WIDTH - 0.35]:
		var marker := MeshInstance3D.new()
		var strip := BoxMesh.new()
		strip.size = Vector3(0.35, 0.006, 3.5)
		marker.mesh = strip
		marker.material_override = paint
		marker.position = Vector3(x, 0.003, BUMP_START + 2.0)
		add_child(marker)
