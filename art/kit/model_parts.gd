extends RefCounted
## Parts of one Blender truck model (.glb), one mesh per part. Baked ambient occlusion
## rides in the vertex colours.

var _scene: PackedScene
var _meshes := {}


func _init(scene: PackedScene) -> void:
	_scene = scene


func mesh(label: String) -> Mesh:
	if _meshes.is_empty():
		var scene := _scene.instantiate()
		for child: Node in scene.get_children():
			if child is MeshInstance3D:
				var part: Mesh = child.mesh
				for surface: int in part.get_surface_count():
					var paint := part.surface_get_material(surface) as BaseMaterial3D
					if paint != null:
						paint.vertex_color_use_as_albedo = true
				_meshes[String(child.name)] = part
		scene.free()
	return _meshes[label]


## Adds part `label` under a new node called `holder` and returns the holder. The mesh
## node is named `piece`, or after the part.
func part(parent: Node3D, label: String, holder: String, piece := "") -> Node3D:
	var node := Node3D.new()
	node.name = holder
	var instance := MeshInstance3D.new()
	instance.name = piece if piece != "" else label
	instance.mesh = mesh(label)
	node.add_child(instance)
	parent.add_child(node)
	return node
