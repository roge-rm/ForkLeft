extends RefCounted
## Outdoor planting from art/models/willow_trees.glb (made by art/blender/willow_trees.py).
## Each variant and depth becomes one MultiMesh on one shared material. Visual only: no collision
## and no shadows.
##
## A site makes one Woodland per batch (near plants, far plants), gives it a seed and a tint, sets a
## budget and exclusions, then plants. Positions are in the parent's local space, exclusions in its XZ.
##   var verge := Woodland.new(4411, Color(1.03, 1.0, 0.94))
##   verge.max_plants = 60
##   verge.exclude(Rect2(-12, -17, 24, 34), 0.4)
##   verge.along({"shrub": [2.0, Vector2(1.0, 1.6)], "grass": [5.0, Vector2(0.4, 0.7)]},
##       Vector3(-14, -0.2, -20), Vector3(-14, -0.2, 20), 1.6, 0.8)
##   verge.build(self, "Verge")

enum Crown { SPRUCE, PINE, FIR, ASPEN }

const TREES := preload("res://art/models/willow_trees.glb")
const SKIN := preload("res://art/shaders/willow_trees.gdshader")
const ATLAS := preload("res://art/textures/willow_trees.png")
const CROWNS := { Crown.SPRUCE: "spruce", Crown.FIR: "fir", Crown.PINE: "pine", Crown.ASPEN: "aspen" }
## Species by name:
##   variants  meshes to pick from; distant plants use the `_far` copy where there is one
##   stature   multiplies the requested height (pines and aspens stand above spruce and fir)
##   spread    range of the sideways scale, which also makes neighbours of one variant differ
##   lean      range of the small lean most plants get; about one in seven leans further
##   wind      grows towards the Woodland's `wind` heading instead of turning freely
const SPECIES := {
	"spruce": {"variants": ["spruce_a", "spruce_b", "spruce_c"]},
	"fir": {"variants": ["fir_a", "fir_b"]},
	"pine": {"variants": ["pine_a", "pine_b"], "stature": 1.12},
	"tall_pine": {"variants": ["pine_a"], "stature": 1.12},
	"aspen": {"variants": ["aspen_a", "aspen_b"], "stature": 1.08},
	"young_conifer": {"variants": ["spruce_young_a", "fir_young_a", "pine_young_a"]},
	"young_spruce": {"variants": ["spruce_young_a"]},
	"young_pine": {"variants": ["pine_young_a"]},
	"windswept_pine": {"variants": ["pine_wind_a"], "wind": true, "lean": Vector2(0.03, 0.08)},
	"street_tree": {"variants": ["street_a"], "lean": Vector2(0.0, 0.03)},
	"poplar": {"variants": ["poplar_a"], "lean": Vector2(0.0, 0.025)},
	"shrub": {"variants": ["shrub_a", "shrub_b"], "spread": Vector2(0.85, 1.3), "lean": Vector2(0.0, 0.04)},
	"scrub": {"variants": ["scrub_a", "juniper_a"], "spread": Vector2(0.8, 1.35), "lean": Vector2(0.0, 0.05)},
	"juniper": {"variants": ["juniper_a"], "spread": Vector2(0.85, 1.4), "lean": Vector2(0.0, 0.03)},
	"grass": {"variants": ["grass_a", "grass_b"], "spread": Vector2(0.8, 1.45), "lean": Vector2(0.0, 0.1)},
	"weeds": {"variants": ["weeds_a", "grass_b"], "spread": Vector2(0.8, 1.3), "lean": Vector2(0.0, 0.1)},
}

static var _meshes := {}
static var _faces := {}
static var _material: ShaderMaterial

## Draws every random choice made by plant(), scatter() and along().
var rng := RandomNumberGenerator.new()
## Site colour cast, multiplied into every plant's own tint.
var tint := Color.WHITE
## Haze range for distant plants, 0 to 1 towards the shader's haze colour.
var haze := Vector2(0.2, 0.32)
## Heading in radians about +Y that windswept species grow towards, 0 for +X.
var wind := 0.0
## Budget caps, 0 for none. Plants over either cap are refused and counted in `refused`.
var max_plants := 0
var max_triangles := 0
var planted := 0
var triangles := 0
var refused := 0

## Mesh name to a list of [Transform3D, tint, haze].
var _plants := {}
## [Rect2 or PackedVector2Array, margin] in local XZ.
var _exclusions: Array = []


func _init(site_seed := 0, site_tint := Color.WHITE) -> void:
	rng.seed = site_seed
	tint = site_tint


## Keeps every plant's footprint, crown spread included, `margin` metres clear of an area.
func exclude(area: Variant, margin := 0.0) -> void:
	assert(area is Rect2 or area is PackedVector2Array)
	_exclusions.append([area, margin])


func is_clear(at: Vector2, radius: float) -> bool:
	for each: Array in _exclusions:
		var reach: float = radius + each[1]
		if each[0] is Rect2:
			if (each[0] as Rect2).grow(reach).has_point(at):
				return false
			continue
		var outline: PackedVector2Array = each[0]
		if Geometry2D.is_point_in_polygon(at, outline):
			return false
		for i: int in outline.size():
			var a := outline[i]
			var b := outline[(i + 1) % outline.size()]
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b)) < reach:
				return false
	return true


## Willow Timber's treeline call. Keeps its own random sequence so the yard stays as it was.
func tree(base: Vector3, height: float, crown: Crown, from: RandomNumberGenerator, distant: bool) -> void:
	plant(CROWNS[crown], base, height, distant, from)


## One plant of a species, `height` metres tall before its stature. Returns false if an exclusion
## or the budget refuses it. Draws from `from` instead of the Woodland's own generator if given.
func plant(species: String, base: Vector3, height: float, distant := false,
		from: RandomNumberGenerator = null) -> bool:
	var draw := from if from != null else rng
	var kind: Dictionary = SPECIES[species]
	var choices: Array = kind.variants
	var key: String = choices[draw.randi_range(0, choices.size() - 1)]
	if distant and _has_mesh(key + "_far"):
		key += "_far"
	var mesh := _mesh(key)
	var bounds := mesh.get_aabb()
	var size: float = height * kind.get("stature", 1.0) / bounds.end.y
	var widths: Vector2 = kind.get("spread", Vector2(0.95, 1.28))
	var spread := draw.randf_range(widths.x, widths.y)
	var leans: Vector2 = kind.get("lean", Vector2(0.0, 0.05))
	var lean := draw.randf_range(leans.x, leans.y) if draw.randf() > 0.15 else draw.randf_range(0.07, 0.11)
	var tilt := draw.randf_range(0.0, TAU)
	var yaw := draw.randf_range(0.0, TAU)
	if kind.get("wind", false):
		# The mesh grows towards its +X, so turn that to the wind and lean the same way.
		yaw = wind + (yaw - PI) * 0.06
		tilt = -wind - PI * 0.5
	var reach := maxf(maxf(absf(bounds.position.x), bounds.end.x), maxf(absf(bounds.position.z), bounds.end.z))
	var radius := reach * size * spread + height * sin(lean)
	if not is_clear(Vector2(base.x, base.z), radius) or _over_budget(key):
		refused += 1
		return false
	var shape := Basis(Vector3(cos(tilt), 0.0, sin(tilt)), lean) * Basis(Vector3.UP, yaw)
	shape = shape * Basis.from_scale(Vector3(spread, 1.0, spread) * size)
	# Brightness and a slight warm or cool cast so neighbours of one variant still differ.
	var shade := draw.randf_range(0.84, 1.08)
	var warmth := draw.randf_range(-1.0, 1.0)
	var colour := Color(shade * (1.0 + warmth * 0.06), shade * (1.0 + warmth * 0.015), shade * (1.0 - warmth * 0.09))
	if tint != Color.WHITE:
		colour *= tint
	var mist := draw.randf_range(haze.x, haze.y) if distant else 0.0
	if not _plants.has(key):
		_plants[key] = []
	_plants[key].append([Transform3D(shape, base), colour, mist])
	planted += 1
	triangles += _faces[key]
	return true


## Fills an area (Rect2 or PackedVector2Array in local XZ) on a jittered grid `spacing` metres
## apart. `fill` is the chance each grid cell gets a plant, `jitter` how far it moves within its
## cell (0 on the grid point, 1 anywhere in the cell). `mix` maps species to [weight, Vector2 heights].
func scatter(mix: Dictionary, area: Variant, spacing: float, ground := 0.0, distant := false,
		fill := 1.0, jitter := 0.9) -> int:
	var bounds: Rect2 = area if area is Rect2 else _outline_bounds(area)
	var count := 0
	for row: int in ceili(bounds.size.y / spacing):
		for column: int in ceili(bounds.size.x / spacing):
			var at := bounds.position + Vector2(column + 0.5 + (rng.randf() - 0.5) * jitter,
				row + 0.5 + (rng.randf() - 0.5) * jitter) * spacing
			if rng.randf() >= fill:
				continue
			var inside: bool = bounds.has_point(at) if area is Rect2 else Geometry2D.is_point_in_polygon(at, area)
			if inside and _plant_from(mix, Vector3(at.x, ground, at.y), distant):
				count += 1
	return count


## Plants along a line about `spacing` apart, each up to `depth` metres to either side of it.
## `jitter` moves each plant along the line by up to that fraction of the spacing.
func along(mix: Dictionary, from: Vector3, to: Vector3, spacing: float, depth := 0.0, distant := false,
		fill := 1.0, jitter := 0.7) -> int:
	var length := Vector2(to.x - from.x, to.z - from.z).length()
	var steps := maxi(1, floori(length / spacing))
	var across := Vector3(-(to.z - from.z), 0.0, to.x - from.x).normalized()
	var count := 0
	for i: int in steps:
		var t := (i + 0.5 + (rng.randf() - 0.5) * jitter) / steps
		var at := from.lerp(to, clampf(t, 0.0, 1.0)) + across * rng.randf_range(-depth, depth)
		if rng.randf() < fill and _plant_from(mix, at, distant):
			count += 1
	return count


func build(parent: Node3D, label: String) -> Node3D:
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
	return holder


func _plant_from(mix: Dictionary, at: Vector3, distant: bool) -> bool:
	var total := 0.0
	for species: String in mix:
		total += float(mix[species][0])
	var pick := rng.randf() * total
	for species: String in mix:
		pick -= float(mix[species][0])
		if pick <= 0.0:
			var heights: Vector2 = mix[species][1]
			return plant(species, at, rng.randf_range(heights.x, heights.y), distant)
	return false


func _over_budget(key: String) -> bool:
	return (max_plants > 0 and planted >= max_plants) \
		or (max_triangles > 0 and triangles + _faces[key] > max_triangles)


static func _outline_bounds(outline: PackedVector2Array) -> Rect2:
	var bounds := Rect2(outline[0], Vector2.ZERO)
	for point: Vector2 in outline:
		bounds = bounds.expand(point)
	return bounds


static func _has_mesh(key: String) -> bool:
	_load()
	return _meshes.has(key)


static func _mesh(key: String) -> Mesh:
	_load()
	return _meshes[key]


static func _load() -> void:
	if not _meshes.is_empty():
		return
	var scene := TREES.instantiate()
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		_meshes[String(node.name)] = mesh
		_faces[String(node.name)] = mesh.get_faces().size() / 3
	scene.free()


static func _shared_material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SKIN
		_material.set_shader_parameter("atlas", ATLAS)
	return _material
