extends RefCounted
## Parts of one Blender truck model (.glb), one mesh per part. Baked ambient occlusion
## rides in the vertex colours. Lamp glass is swapped for a lens that only glows forward.

const LensShader := preload("res://art/shaders/lamp_lens.gdshader")
const LENS := "lamp_glass"

static var _lenses := {}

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
						if paint.resource_name == LENS:
							part.surface_set_material(surface, lens(paint))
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


## A forward-only lens in the colours of the model's lamp glass, made once per glass.
static func lens(glass: BaseMaterial3D) -> ShaderMaterial:
	if not _lenses.has(glass):
		var made := ShaderMaterial.new()
		made.resource_name = LENS
		made.shader = LensShader
		made.set_shader_parameter("glass", glass.albedo_color)
		made.set_shader_parameter("light", glass.emission * glass.emission_energy_multiplier)
		_lenses[glass] = made
	return _lenses[glass]
