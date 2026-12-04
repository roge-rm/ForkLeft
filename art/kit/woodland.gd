extends RefCounted
## Willow treeline from art/models/willow_trees.glb (made by art/blender/willow_trees.py).
## Each variant and depth becomes one MultiMesh on one shared material. Visual only, no collision.

enum Crown { SPRUCE, PINE, FIR, ASPEN }

const TREES := preload("res://art/models/willow_trees.glb")
const SKIN := preload("res://art/shaders/willow_trees.gdshader")
const ATLAS := preload("res://art/textures/willow_trees.png")
const VARIANTS := {
	Crown.SPRUCE: ["spruce_a", "spruce_b", "spruce_c"],
	Crown.FIR: ["fir_a", "fir_b"],
	Crown.PINE: ["pine_a", "pine_b"],
	Crown.ASPEN: ["aspen_a", "aspen_b"],
}
## Pines and aspens stand a little above the spruce and fir of the same requested height.
const STATURE := { Crown.SPRUCE: 1.0, Crown.FIR: 1.0, Crown.PINE: 1.12, Crown.ASPEN: 1.08 }

static var _meshes := {}
static var _material: ShaderMaterial

## Mesh name to a list of [Transform3D, tint, haze].
var _plants := {}


func tree(base: Vector3, height: float, crown: Crown, rng: RandomNumberGenerator, distant: bool) -> void:
	var choices: Array = VARIANTS[crown]
	var key: String = choices[rng.randi_range(0, choices.size() - 1)] + ("_far" if distant else "")
	var mesh := _mesh(key)
	var size: float = height * STATURE[crown] / mesh.get_aabb().end.y
	var spread := rng.randf_range(0.95, 1.28)
	var lean := rng.randf_range(0.0, 0.05) if rng.randf() > 0.15 else rng.randf_range(0.07, 0.11)
	var tilt := rng.randf_range(0.0, TAU)
	var shape := Basis(Vector3(cos(tilt), 0.0, sin(tilt)), lean) * Basis(Vector3.UP, rng.randf_range(0.0, TAU))
	shape = shape * Basis.from_scale(Vector3(spread, 1.0, spread) * size)
	# Brightness and a slight warm or cool cast so neighbours of one variant still differ.
	var shade := rng.randf_range(0.84, 1.08)
	var warmth := rng.randf_range(-1.0, 1.0)
	var tint := Color(shade * (1.0 + warmth * 0.06), shade * (1.0 + warmth * 0.015), shade * (1.0 - warmth * 0.09))
	var haze := rng.randf_range(0.2, 0.32) if distant else 0.0
	if not _plants.has(key):
		_plants[key] = []
	_plants[key].append([Transform3D(shape, base), tint, haze])


func build(parent: Node3D, label: String) -> void:
	var holder := Node3D.new()
	holder.name = label
	var keys := _plants.keys()
	keys.sort()
	for key: String in keys:
		var plants: Array = _plants[key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.use_custom_data = true
		batch.mesh = _mesh(key)
		batch.instance_count = plants.size()
		for i: int in plants.size():
			batch.set_instance_transform(i, plants[i][0])
			batch.set_instance_color(i, plants[i][1])
			batch.set_instance_custom_data(i, Color(plants[i][2], 0.0, 0.0, 0.0))
		var trees := MultiMeshInstance3D.new()
		trees.name = key
		trees.multimesh = batch
		trees.material_override = _shared_material()
		trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(trees)
	parent.add_child(holder)


static func _mesh(key: String) -> Mesh:
	if _meshes.is_empty():
		var scene := TREES.instantiate()
		for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[String(node.name)] = (node as MeshInstance3D).mesh
		scene.free()
	return _meshes[key]


static func _shared_material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SKIN
		_material.set_shader_parameter("atlas", ATLAS)
	return _material
