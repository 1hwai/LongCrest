@tool
extends EditorScenePostImport

const OPAQUE_MATERIALS := [
	"chrome", "mirror", "black", "interior", "LicPlate_black", "LicPlate_blue",
	"LicPlate_white", "LicPlate_yellow", "mattemetal", "brakedisk", "tire",
]


func _post_import(scene: Node) -> Object:
	var meshes := scene.find_children("*", "MeshInstance3D", true, false)
	var updated: Dictionary = {}
	for node: MeshInstance3D in meshes:
		for surface in node.mesh.get_surface_count():
			var material := node.mesh.surface_get_material(surface) as StandardMaterial3D
			if material == null or updated.has(material):
				continue
			updated[material] = true
			var material_name := material.resource_name.get_slice(".", 0)
			# Some solid parts in the source GLB are tagged as transmissive glass.
			if material_name in OPAQUE_MATERIALS:
				material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				material.albedo_color.a = 1.0
			# Window and lamp materials keep their alpha without screen refraction.
			material.refraction_enabled = false
	return scene
