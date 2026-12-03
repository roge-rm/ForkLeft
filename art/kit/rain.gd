extends Node3D
## Rain on an outdoor site: an overcast sky and dimmer sun by day, light fog, a wet look on the
## ground and floor paint, puddles and steel road plates at seeded spots away from the work, one
## particle system of falling streaks that follows the camera, and drops along the top of the
## view in cab view. Grip comes from a WetGround set on the site's ground bodies.
## Apply after NightLighting and clear before it, so each puts back what it changed.

const Kit := preload("res://art/kit/service_kit.gd")
const WetGround := preload("res://scripts/wet_ground.gd")
const Ground := preload("res://art/shaders/yard_ground.gdshader")
const PuddleShader := preload("res://art/shaders/puddle.gdshader")
const PlateShader := preload("res://art/shaders/road_plate.gdshader")
const CabShader := preload("res://art/shaders/cab_rain.gdshader")

const NODE := &"RainSite"
const CAB_NODE := &"CabRain"
const DRY_SETTINGS := &"dry_settings"
const WET_MATERIALS := &"rain_wet"
const RAIN_ROOT := &"rain_root"
# Render layer of the cab drops, left out of the fork camera's cull mask.
const LAYER := 19
# Falling streaks in a box around the camera, in metres. Lifetime covers the fall from the top.
const STREAKS := 520
const STREAK_BOX := Vector3(9.0, 0.6, 9.0)
const STREAK_HEIGHT := 6.5
const STREAK_SPEED := 13.0
const PLATES := 2
const PLATE_SIZE := Vector2(2.4, 1.5)
const PUDDLES := 9
# Clear space between a puddle or plate and any pickup or drop, in metres.
const WORK_CLEARANCE := 2.0
# Ray mask: course structure and movable scenery.
const GROUND_MASK := 1 | 16
const OVERCAST_AMBIENT := Color(0.80, 0.84, 0.90)
const OVERCAST_AMBIENT_ENERGY := 0.40
const OVERCAST_SUN := Color(0.80, 0.85, 0.93)
const SUN_DIMMING := 0.45

static var _overcast_sky: Sky
static var _streak_material := {}

var camera: Camera3D
var night := false
var _rng := RandomNumberGenerator.new()
var _work: Array = []
var _pickups: Array = []
var _drops: Array = []
var _wet: WetGround
var _streaks: CPUParticles3D
var _cab: MeshInstance3D
var _placed := false
var _tries := 0


## Rain on the site under `root`. Pickups and drops are in world space; the seed picks the
## puddle and plate spots, so a restart puts them back in the same places.
static func apply(environment: Environment, sun: DirectionalLight3D, root: Node3D, view: Camera3D,
		pickups: Array, drops: Array, seed_value: int, is_night: bool) -> void:
	clear(environment, sun, view)
	if root == null:
		return
	environment.set_meta(RAIN_ROOT, root)
	environment.set_meta(DRY_SETTINGS, {"sky": environment.sky, "ambient": environment.ambient_light_color,
		"energy": environment.ambient_light_energy, "background": environment.background_color,
		"fog": environment.fog_enabled, "fog_colour": environment.fog_light_color,
		"fog_density": environment.fog_density, "fog_sky": environment.fog_sky_affect})
	sun.set_meta(DRY_SETTINGS, {"colour": sun.light_color, "energy": sun.light_energy,
		"opacity": sun.shadow_opacity, "sky_mode": sun.sky_mode})
	environment.fog_enabled = true
	if is_night:
		environment.fog_light_color = Color("141b26")
		environment.fog_density = 0.022
		environment.fog_sky_affect = 0.4
		sun.light_energy *= 0.6
	else:
		environment.sky = overcast_sky()
		environment.background_color = Color("8d949b")
		environment.ambient_light_color = OVERCAST_AMBIENT
		environment.ambient_light_energy = OVERCAST_AMBIENT_ENERGY
		environment.fog_light_color = Color("9aa2aa")
		environment.fog_density = 0.011
		environment.fog_sky_affect = 0.25
		sun.light_color = OVERCAST_SUN
		sun.light_energy *= SUN_DIMMING
		sun.shadow_opacity = 0.5
		sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY

	# The ground and paint materials are shared with every other site, so the wet look goes on
	# copies set as overrides on this site's meshes. Clear puts the old overrides back.
	var wet := WetGround.new()
	var copies := {}
	var swapped: Array[Dictionary] = []
	for found: Node in root.find_children("*", "MeshInstance3D", true, false):
		var art := found as MeshInstance3D
		if art.mesh == null or not art.is_visible_in_tree():
			continue
		for surface: int in art.mesh.get_surface_count():
			var made := art.get_active_material(surface) as ShaderMaterial
			if made == null:
				continue
			var paint := Kit.is_paint(made)
			if paint and (made.get_shader_parameter("albedo") as Color).get_luminance() > 0.45:
				wet.add_mesh(art.mesh, surface, art.global_transform, WetGround.PAINT)
			if not paint and made.shader != Kit.FLOOR and made.shader != Ground:
				continue
			if not copies.has(made):
				var copy := made.duplicate() as ShaderMaterial
				copy.set_shader_parameter("wetness", 1.0)
				copies[made] = copy
			if art.material_override == made:
				swapped.append({"art": art, "surface": -1, "old": made})
				art.material_override = copies[made]
				break
			swapped.append({"art": art, "surface": surface, "old": art.get_surface_override_material(surface)})
			art.set_surface_override_material(surface, copies[made])
	root.set_meta(WET_MATERIALS, swapped)
	for found: Node in root.find_children("*", "StaticBody3D", true, false):
		found.set_meta(WetGround.RAIN, wet)

	var site := new()
	site.name = NODE
	site.camera = view
	site.night = is_night
	site._wet = wet
	site._pickups = pickups.duplicate()
	site._drops = drops.duplicate()
	site._work = pickups + drops
	site._rng.seed = seed_value
	root.add_child(site)
	var cab := MeshInstance3D.new()
	cab.name = CAB_NODE
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	cab.mesh = quad
	cab.extra_cull_margin = 16384.0
	cab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cab.layers = 1 << (LAYER - 1)
	var drops_material := ShaderMaterial.new()
	drops_material.shader = CabShader
	drops_material.set_shader_parameter("night", 1.0 if is_night else 0.0)
	cab.material_override = drops_material
	cab.position = Vector3(0, 0, -0.3)
	cab.visible = false
	view.add_child(cab)
	site._cab = cab


## Puts back the dry sky, sun, ground and grip, and removes the rain nodes.
static func clear(environment: Environment, sun: DirectionalLight3D, view: Camera3D) -> void:
	if environment.has_meta(DRY_SETTINGS):
		var dry: Dictionary = environment.get_meta(DRY_SETTINGS)
		environment.sky = dry.sky
		environment.ambient_light_color = dry.ambient
		environment.ambient_light_energy = dry.energy
		environment.background_color = dry.background
		environment.fog_enabled = dry.fog
		environment.fog_light_color = dry.fog_colour
		environment.fog_density = dry.fog_density
		environment.fog_sky_affect = dry.fog_sky
		environment.remove_meta(DRY_SETTINGS)
	if sun.has_meta(DRY_SETTINGS):
		var dry: Dictionary = sun.get_meta(DRY_SETTINGS)
		sun.light_color = dry.colour
		sun.light_energy = dry.energy
		sun.shadow_opacity = dry.opacity
		sun.sky_mode = dry.sky_mode
		sun.remove_meta(DRY_SETTINGS)
	if view != null:
		var cab := view.get_node_or_null(NodePath(CAB_NODE))
		if cab != null:
			view.remove_child(cab)
			cab.queue_free()
	if not environment.has_meta(RAIN_ROOT):
		return
	var root: Variant = environment.get_meta(RAIN_ROOT)
	environment.remove_meta(RAIN_ROOT)
	if not is_instance_valid(root):
		return
	for swap: Dictionary in (root as Node).get_meta(WET_MATERIALS, []):
		var art: Variant = swap.art
		if not is_instance_valid(art):
			continue
		if swap.surface < 0:
			(art as MeshInstance3D).material_override = swap.old
		else:
			(art as MeshInstance3D).set_surface_override_material(swap.surface, swap.old)
	(root as Node).remove_meta(WET_MATERIALS)
	for found: Node in (root as Node).find_children("*", "StaticBody3D", true, false):
		if found.has_meta(WetGround.RAIN):
			found.remove_meta(WetGround.RAIN)
	var old := (root as Node).get_node_or_null(NodePath(NODE))
	if old != null:
		(root as Node).remove_child(old)
		old.queue_free()


static func is_raining(root: Node) -> bool:
	return root != null and root.has_node(NodePath(NODE))


func _ready() -> void:
	_streaks = CPUParticles3D.new()
	_streaks.name = "Streaks"
	_streaks.top_level = true
	_streaks.local_coords = false
	_streaks.amount = STREAKS
	_streaks.lifetime = (STREAK_HEIGHT + 1.5) / STREAK_SPEED
	_streaks.preprocess = _streaks.lifetime
	_streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_streaks.emission_box_extents = STREAK_BOX
	_streaks.direction = Vector3(0.05, -1.0, 0.02)
	_streaks.spread = 2.0
	_streaks.gravity = Vector3.ZERO
	_streaks.initial_velocity_min = STREAK_SPEED * 0.92
	_streaks.initial_velocity_max = STREAK_SPEED * 1.08
	_streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var streak := QuadMesh.new()
	streak.size = Vector2(0.013, 0.46)
	streak.material = streak_material(night)
	_streaks.mesh = streak
	add_child(_streaks)
	_follow()


func _process(_delta: float) -> void:
	_follow()


func _physics_process(_delta: float) -> void:
	if not _placed:
		_place()


func _follow() -> void:
	if not is_instance_valid(camera) or _streaks == null:
		return
	var ahead := -camera.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized() * 3.0 if ahead.length() > 0.01 else Vector3.ZERO
	_streaks.global_position = camera.global_position + ahead + Vector3.UP * STREAK_HEIGHT
	if is_instance_valid(_cab):
		var rig := camera.get_parent()
		_cab.visible = rig != null and rig.get("in_cab") == true and rig.get("operator_off_truck") != true


## Puddles and road plates, once the site's ground answers rays. Plates go on the way from a
## pickup to a drop, puddles anywhere flat and clear.
func _place() -> void:
	var space := get_world_3d().direct_space_state
	_tries += 1
	if not _work.is_empty() and _ground(space, _work[0] + Vector3.UP * 0.5).is_empty() and _tries < 10:
		return
	_placed = true
	var taken: Array[Vector3] = []
	var plates := Node3D.new()
	plates.name = "RoadPlates"
	add_child(plates)
	var plate_material := ShaderMaterial.new()
	plate_material.shader = PlateShader
	var plate_mesh := Kit.bevel_box_mesh(Vector3(PLATE_SIZE.x, 0.016, PLATE_SIZE.y), 0.005)
	var reach := PLATE_SIZE.length() * 0.5
	for attempt: int in 40:
		if plates.get_child_count() >= PLATES or _pickups.is_empty() or _drops.is_empty():
			break
		var from: Vector3 = _pickups[_rng.randi() % _pickups.size()]
		var to: Vector3 = _drops[_rng.randi() % _drops.size()]
		var along := (to - from) * Vector3(1, 0, 1)
		if along.length() < 2.0 * (WORK_CLEARANCE + reach):
			continue
		var side := Vector3(-along.z, 0, along.x).normalized()
		var at := from.lerp(to, _rng.randf_range(0.3, 0.7)) + side * _rng.randf_range(-0.6, 0.6)
		var floor_y: Variant = _clear_spot(space, at, reach, taken)
		if floor_y == null:
			continue
		at.y = floor_y
		taken.append(Vector3(at.x, reach, at.z))
		var yaw := atan2(along.x, along.z)
		var plate := MeshInstance3D.new()
		plate.name = "RoadPlate"
		plate.mesh = plate_mesh
		plate.material_override = plate_material
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plates.add_child(plate)
		plate.global_transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * 0.008)
		_wet.add_rect(at, PLATE_SIZE, yaw, WetGround.STEEL)
	var puddles := Node3D.new()
	puddles.name = "Puddles"
	add_child(puddles)
	var bounds := _bounds()
	for attempt: int in 200:
		if puddles.get_child_count() >= PUDDLES or bounds.size == Vector2.ZERO:
			break
		var size := Vector2(_rng.randf_range(0.9, 2.2), _rng.randf_range(0.7, 1.5))
		var at := Vector3(_rng.randf_range(bounds.position.x, bounds.end.x), 0.0,
			_rng.randf_range(bounds.position.y, bounds.end.y))
		var floor_y: Variant = _clear_spot(space, at, size.x * 0.5, taken)
		if floor_y == null:
			continue
		taken.append(Vector3(at.x, size.x * 0.5, at.z))
		var puddle := MeshInstance3D.new()
		puddle.name = "Puddle"
		var quad := QuadMesh.new()
		quad.orientation = PlaneMesh.FACE_Y
		quad.size = size
		puddle.mesh = quad
		var made := ShaderMaterial.new()
		made.shader = PuddleShader
		made.set_shader_parameter("seed", _rng.randf() * 100.0)
		made.set_shader_parameter("night", 1.0 if night else 0.0)
		puddle.material_override = made
		puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puddles.add_child(puddle)
		puddle.global_transform = Transform3D(Basis(Vector3.UP, _rng.randf() * PI), at + Vector3.UP * (floor_y + 0.019))


## The floor height at a spot that is flat, on open ground and clear of the work and other
## puddles and plates, or null.
func _clear_spot(space: PhysicsDirectSpaceState3D, at: Vector3, radius: float, taken: Array[Vector3]) -> Variant:
	var flat := Vector2(at.x, at.z)
	for point: Vector3 in _work:
		if flat.distance_to(Vector2(point.x, point.z)) < WORK_CLEARANCE + radius:
			return null
	for other: Vector3 in taken:
		if flat.distance_to(Vector2(other.x, other.z)) < other.y + radius + 0.6:
			return null
	var centre := _ground(space, at)
	if centre.is_empty():
		return null
	var height: float = centre.position.y
	for angle: int in 8:
		var edge := at + Vector3(radius + 0.25, 0, 0).rotated(Vector3.UP, angle * PI * 0.25)
		var hit := _ground(space, edge)
		if hit.is_empty() or absf(hit.position.y - height) > 0.02:
			return null
	return height


## A ray down onto open floor: a static body near ground level with a level face.
func _ground(space: PhysicsDirectSpaceState3D, at: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, 3.0, at.z), Vector3(at.x, -1.0, at.z), GROUND_MASK)
	var hit := space.intersect_ray(query)
	if hit.is_empty() or not hit.collider is StaticBody3D or hit.normal.y < 0.995 or absf(hit.position.y) > 0.06:
		return {}
	return hit


## Where puddles may go in world x and z: around the work. Rays keep them on open floor.
func _bounds() -> Rect2:
	if _work.is_empty():
		return Rect2()
	var area := Rect2(Vector2(_work[0].x, _work[0].z), Vector2.ZERO)
	for point: Vector3 in _work:
		area = area.expand(Vector2(point.x, point.z))
	return area.grow(7.0)


## Falling streaks: thin upright quads, faded out close to the camera so none fall inside the cab.
static func streak_material(dark: bool) -> StandardMaterial3D:
	if not _streak_material.has(dark):
		var made := StandardMaterial3D.new()
		made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		made.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		made.billboard_keep_scale = true
		made.albedo_color = Color(0.55, 0.62, 0.72, 0.24) if dark else Color(0.86, 0.89, 0.93, 0.30)
		made.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		made.distance_fade_min_distance = 0.9
		made.distance_fade_max_distance = 2.4
		made.disable_receive_shadows = true
		_streak_material[dark] = made
	return _streak_material[dark]


static func overcast_sky() -> Sky:
	if _overcast_sky == null:
		var paint := ProceduralSkyMaterial.new()
		paint.sky_top_color = Color("6c7782")
		paint.sky_horizon_color = Color("a3aab1")
		paint.ground_bottom_color = Color("4c4f50")
		paint.ground_horizon_color = Color("a3aab1")
		paint.sun_angle_max = 1.0
		_overcast_sky = Sky.new()
		_overcast_sky.sky_material = paint
	return _overcast_sky
