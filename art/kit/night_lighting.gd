extends RefCounted
## Night look for a work site: a dark sky, lower ambient, moonlight outdoors and the site's own
## lamps turned into emissive fixtures with painted light pools on the floor. Two real lights stay
## near the work area, so with the moon and a headlight no more than four lights are on screen.
## Day values are kept as metadata and put back when the next shift is a day shift.

const NIGHT_NODE := &"NightSite"
const CULLED := &"night_culled"
const DAY_SETTINGS := &"day_settings"
const LIT_ROOT := &"night_root"
# Sites with a roof over the work area. These keep more ambient light and no moon.
const INDOOR := ["cedar", "alder", "pine", "northline", "foundry", "meridian"]
const REAL_LIGHTS := 2
const LAMP_COLOUR := Color("ffe9c4")
const COOL_LAMP := Color("e1ecff")
const OUTDOOR_AMBIENT := Color(0.50, 0.58, 0.80)
const OUTDOOR_AMBIENT_ENERGY := 0.26
const INDOOR_AMBIENT := Color(0.86, 0.87, 0.91)
const INDOOR_AMBIENT_ENERGY := 0.30
const MOON := Color(0.66, 0.74, 1.0)
const MOON_ENERGY := 0.16
# Floodlight height over the work area at outdoor sites, in metres.
const FLOOD_HEIGHT := 7.0

static var _night_sky: Sky
static var _pool_texture: GradientTexture2D
static var _materials := {}


## Sets the site for night or day. Root is the site's layout node; work holds the shift's
## pickup and drop points in world space.
static func apply(environment: Environment, sun: DirectionalLight3D, root: Node3D, site: String, work: Array,
		night: bool) -> void:
	_restore(environment, sun, root)
	if not night or root == null:
		return
	var indoor := site in INDOOR
	environment.set_meta(DAY_SETTINGS, {"sky": environment.sky, "ambient": environment.ambient_light_color,
		"energy": environment.ambient_light_energy, "background": environment.background_color})
	sun.set_meta(DAY_SETTINGS, {"visible": sun.visible, "colour": sun.light_color, "energy": sun.light_energy,
		"shadow": sun.shadow_enabled})
	environment.sky = night_sky()
	environment.background_color = Color("0a0f1a")
	environment.ambient_light_color = INDOOR_AMBIENT if indoor else OUTDOOR_AMBIENT
	environment.ambient_light_energy = INDOOR_AMBIENT_ENERGY if indoor else OUTDOOR_AMBIENT_ENERGY
	sun.visible = not indoor
	sun.light_color = MOON
	sun.light_energy = MOON_ENERGY
	sun.shadow_enabled = false

	environment.set_meta(LIT_ROOT, root)
	var centre := _centre(work)
	var night_site := Node3D.new()
	night_site.name = NIGHT_NODE
	root.add_child(night_site)
	var culled: Array[Light3D] = []
	var fixtures: Array[Dictionary] = []
	for found: Node in root.find_children("*", "Light3D", true, false):
		var light := found as Light3D
		if light == null or not light.is_visible_in_tree() or light is DirectionalLight3D:
			continue
		light.visible = false
		culled.append(light)
		var at := root.to_local(light.global_position)
		var reach: float = light.omni_range if light is OmniLight3D else (light as SpotLight3D).spot_range
		fixtures.append({"at": at, "colour": light.light_color, "reach": reach, "spot": light is SpotLight3D})
	root.set_meta(CULLED, culled)
	for fixture: Dictionary in fixtures:
		_fixture(night_site, fixture.at, fixture.colour, fixture.reach, fixture.spot)
	# Real lights over the work area: the site's own lamps nearest the pickups and drops indoors,
	# floodlights overhead outdoors.
	var targets := _targets(work, centre)
	for target: Vector3 in targets.slice(0, REAL_LIGHTS):
		var local := root.to_local(target)
		var lamp := OmniLight3D.new()
		lamp.name = "NightLamp"
		lamp.shadow_enabled = false
		if indoor and not fixtures.is_empty():
			var nearest: Dictionary = fixtures[0]
			for fixture: Dictionary in fixtures:
				if _flat(fixture.at).distance_to(_flat(local)) < _flat(nearest.at).distance_to(_flat(local)):
					nearest = fixture
			lamp.position = nearest.at
			lamp.light_color = nearest.colour
			lamp.light_energy = 1.15
			lamp.omni_range = 11.0
			lamp.omni_attenuation = 0.9
		else:
			lamp.position = Vector3(local.x, FLOOD_HEIGHT, local.z)
			lamp.light_color = LAMP_COLOUR
			lamp.light_energy = 1.6
			lamp.omni_range = 14.0
			lamp.omni_attenuation = 0.8
			_pool(night_site, Vector3(local.x, 0.0, local.z), 5.5, LAMP_COLOUR, 0.10)
		night_site.add_child(lamp)


## Points to light: the middle of the pickups and the middle of the drops, or the one middle
## when they are close together.
static func _targets(work: Array, centre: Vector3) -> Array[Vector3]:
	if work.size() < 2:
		return [centre]
	var half := work.size() / 2
	var pickups := _centre(work.slice(0, half))
	var drops := _centre(work.slice(half))
	if _flat(pickups).distance_to(_flat(drops)) < 7.0:
		return [centre]
	return [pickups, drops]


static func _restore(environment: Environment, sun: DirectionalLight3D, root: Node3D) -> void:
	if environment.has_meta(DAY_SETTINGS):
		var day: Dictionary = environment.get_meta(DAY_SETTINGS)
		environment.sky = day.sky
		environment.ambient_light_color = day.ambient
		environment.ambient_light_energy = day.energy
		environment.background_color = day.background
		environment.remove_meta(DAY_SETTINGS)
	if sun.has_meta(DAY_SETTINGS):
		var day: Dictionary = sun.get_meta(DAY_SETTINGS)
		sun.visible = day.visible
		sun.light_color = day.colour
		sun.light_energy = day.energy
		sun.shadow_enabled = day.shadow
		sun.remove_meta(DAY_SETTINGS)
	# The last lit site may not be the one given, when the next shift is somewhere else.
	if environment.has_meta(LIT_ROOT):
		var lit: Variant = environment.get_meta(LIT_ROOT)
		environment.remove_meta(LIT_ROOT)
		if is_instance_valid(lit) and lit != root:
			_restore_site(lit)
	if root != null:
		_restore_site(root)


## Turns the site's own lamps back on and removes the night fixtures.
static func _restore_site(root: Node3D) -> void:
	if root.has_meta(CULLED):
		for light: Light3D in root.get_meta(CULLED):
			if is_instance_valid(light):
				light.visible = true
		root.remove_meta(CULLED)
	var old := root.get_node_or_null(NodePath(NIGHT_NODE))
	if old != null:
		root.remove_child(old)
		old.queue_free()


## A lamp that is off at night: a glowing face where the light was and a pool on the floor under it.
static func _fixture(parent: Node3D, at: Vector3, colour: Color, reach: float, spot: bool) -> void:
	var face := MeshInstance3D.new()
	face.name = "LampFace"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.42, 0.42) if spot else Vector2(1.9, 0.16)
	face.mesh = quad
	face.material_override = glow(colour)
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	face.position = at + Vector3.DOWN * 0.04
	face.rotation.x = PI * 0.5
	parent.add_child(face)
	if at.y > 0.6:
		_pool(parent, Vector3(at.x, 0.0, at.z), clampf(reach * 0.36, 1.6, 4.2), colour, 0.13 if spot else 0.09)


## A soft round patch of light added over the floor at the given point.
static func _pool(parent: Node3D, at: Vector3, radius: float, colour: Color, strength: float) -> void:
	var pool := MeshInstance3D.new()
	pool.name = "LightPool"
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * radius * 2.0
	quad.orientation = PlaneMesh.FACE_Y
	pool.mesh = quad
	pool.material_override = pool_material(colour, strength)
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.position = at + Vector3.UP * 0.018
	parent.add_child(pool)


## Unshaded glowing material for lamp faces and lenses.
static func glow(colour: Color) -> StandardMaterial3D:
	var key := ["glow", colour]
	if not _materials.has(key):
		var made := StandardMaterial3D.new()
		made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		made.albedo_color = colour
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
		_materials[key] = made
	return _materials[key]


## Soft round spot for painted light: light pools and headlight pools add to the floor,
## the blue spot (mixed) paints over it so it stays blue on a bright floor.
static func pool_material(colour: Color, strength: float, mixed := false) -> StandardMaterial3D:
	var key := ["pool", colour, strength, mixed]
	if not _materials.has(key):
		var made := StandardMaterial3D.new()
		made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		made.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if mixed else BaseMaterial3D.BLEND_MODE_ADD
		made.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		made.albedo_color = Color(colour.r, colour.g, colour.b, strength)
		made.albedo_texture = pool_texture()
		made.disable_receive_shadows = true
		_materials[key] = made
	return _materials[key]


static func pool_texture() -> GradientTexture2D:
	if _pool_texture == null:
		var fade := Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 1))
		fade.set_color(1, Color(1, 1, 1, 0))
		fade.add_point(0.45, Color(1, 1, 1, 0.55))
		_pool_texture = GradientTexture2D.new()
		_pool_texture.gradient = fade
		_pool_texture.fill = GradientTexture2D.FILL_RADIAL
		_pool_texture.fill_from = Vector2(0.5, 0.5)
		_pool_texture.fill_to = Vector2(0.5, 0.0)
		_pool_texture.width = 128
		_pool_texture.height = 128
	return _pool_texture


static func night_sky() -> Sky:
	if _night_sky == null:
		var paint := ProceduralSkyMaterial.new()
		paint.sky_top_color = Color("060b17")
		paint.sky_horizon_color = Color("1c2638")
		paint.ground_bottom_color = Color("0a0b0e")
		paint.ground_horizon_color = Color("1c2638")
		paint.sun_angle_max = 1.0
		paint.sky_energy_multiplier = 1.0
		_night_sky = Sky.new()
		_night_sky.sky_material = paint
	return _night_sky


static func _centre(points: Array) -> Vector3:
	if points.is_empty():
		return Vector3.ZERO
	var sum := Vector3.ZERO
	for at: Vector3 in points:
		sum += at
	return sum / points.size()


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)
