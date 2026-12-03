extends Node3D
## Night lights on a truck: two work lamps on the front of the overhead guard, an amber beacon on
## top and a blue warning spot on the floor ahead. The player's truck gets one real spot light for
## the lamps; other trucks get a painted pool instead, to keep the light count down.
## Lamps sit from the guard's collision box, so they fit every truck in the fleet.

const Kit := preload("res://art/kit/service_kit.gd")
const NightLighting := preload("res://art/kit/night_lighting.gd")

const NODE := &"NightLights"
const LENS := Color("fff6e0")
const BLUE := Color(0.16, 0.42, 1.0)
const AMBER := Color("ffae2e")
const AMBER_DIM := Color("5a3a12")
# How far ahead of the guard's front edge the blue spot lands, in metres.
const BLUE_AHEAD := 3.4
const BLUE_SIZE := Vector2(0.8, 1.1)
const POOL_AHEAD := 2.8
const POOL_SIZE := Vector2(2.6, 4.2)
const BEACON_PERIOD := 0.9

var _truck: RigidBody3D
var _fitted := -1
var _real := true
var _front := 0.0
var _headlight: SpotLight3D
var _lamps: Array[MeshInstance3D] = []
var _beacon: MeshInstance3D
var _beacon_on := true
var _blue: MeshInstance3D
var _pool: MeshInstance3D
var _clock := 0.0
static var _lens: StandardMaterial3D


## The truck's lights, made on first use.
static func of(truck: RigidBody3D) -> Node3D:
	var found := truck.get_node_or_null(NodePath(NODE)) as Node3D
	if found == null:
		found = new()
		found.name = NODE
		truck.add_child(found)
	return found


## On with a real spot light for the player's truck, or with a painted pool for others.
## `blue_by_day` keeps the blue spot showing when the rest is off (the Blue spot upgrade).
func set_lit(on: bool, real_light: bool, blue_by_day := false) -> void:
	_real = real_light
	var blue := on or blue_by_day
	visible = blue
	_headlight.visible = on and real_light
	for lamp: MeshInstance3D in _lamps:
		lamp.visible = on
	_beacon.visible = on
	_pool.visible = on and not real_light
	_blue.visible = blue
	set_physics_process(blue)
	set_process(on)
	if blue:
		_fit()
		_place_floor_spots()


## True while the blue floor spot is showing.
func blue_showing() -> bool:
	return visible and _blue.visible


func _ready() -> void:
	_truck = get_parent() as RigidBody3D
	_headlight = SpotLight3D.new()
	_headlight.name = "Headlight"
	_headlight.light_color = Color("fff1da")
	_headlight.light_energy = 3.2
	_headlight.spot_range = 17.0
	_headlight.spot_angle = 36.0
	_headlight.spot_angle_attenuation = 0.8
	_headlight.spot_attenuation = 0.7
	_headlight.shadow_enabled = false
	add_child(_headlight)
	# Lenses face forward only, so they don't show through the guard from behind.
	if _lens == null:
		_lens = NightLighting.glow(LENS).duplicate()
		_lens.cull_mode = BaseMaterial3D.CULL_BACK
	var housing := BoxMesh.new()
	housing.size = Vector3(0.17, 0.11, 0.07)
	var lens := QuadMesh.new()
	lens.size = Vector2(0.13, 0.075)
	for side: float in [-1.0, 1.0]:
		var box := MeshInstance3D.new()
		box.mesh = housing
		box.material_override = Kit.material(Kit.MAST)
		add_child(box)
		var face := MeshInstance3D.new()
		face.mesh = lens
		face.material_override = _lens
		face.position = Vector3(0, 0, -0.037)
		face.rotation.y = PI
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		box.add_child(face)
		box.set_meta("side", side)
		_lamps.append(box)
	_beacon = MeshInstance3D.new()
	var dome := CylinderMesh.new()
	dome.top_radius = 0.045
	dome.bottom_radius = 0.06
	dome.height = 0.09
	dome.radial_segments = 10
	dome.rings = 0
	_beacon.mesh = dome
	_beacon.material_override = NightLighting.glow(AMBER)
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beacon)
	_blue = _floor_quad(BLUE_SIZE, NightLighting.pool_material(BLUE, 0.95, true))
	_pool = _floor_quad(POOL_SIZE, NightLighting.pool_material(Color("ffe2b0"), 0.22))


func _floor_quad(extent: Vector2, paint: Material) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = extent
	quad.orientation = PlaneMesh.FACE_Y
	var spot := MeshInstance3D.new()
	spot.mesh = quad
	spot.material_override = paint
	spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spot.top_level = true
	add_child(spot)
	return spot


## Places the lamps at the front corners of the overhead guard and aims the light down the forks.
func _fit() -> void:
	var guard := _truck.get_node_or_null(^"OverheadGuard") as CollisionShape3D
	if guard == null or not guard.shape is BoxShape3D:
		return
	_fitted = _truck.profile_index
	var size: Vector3 = (guard.shape as BoxShape3D).size
	var centre := guard.position
	var under := centre.y - size.y * 0.5 - 0.07
	_front = centre.z - size.z * 0.5
	for lamp: MeshInstance3D in _lamps:
		var side: float = lamp.get_meta("side")
		lamp.position = Vector3(centre.x + side * (size.x * 0.5 - 0.07), under, _front + 0.01)
	_beacon.position = Vector3(centre.x - size.x * 0.25, centre.y + size.y * 0.5 + 0.045, centre.z + size.z * 0.5 - 0.12)
	# The light sits just ahead of the mast so the rails right next to it don't glare.
	var mast := _truck.get_node_or_null(^"MastMount") as Node3D
	var ahead := minf(_front, mast.position.z) - 0.3 if mast != null else _front - 0.05
	_headlight.position = Vector3(centre.x, under, ahead)
	_headlight.rotation = Vector3(deg_to_rad(-24.0), 0, 0)


func _process(delta: float) -> void:
	if _truck.profile_index != _fitted:
		_fit()
	_clock = fmod(_clock + delta, BEACON_PERIOD)
	var on := _clock < BEACON_PERIOD * 0.5
	if on != _beacon_on:
		_beacon_on = on
		_beacon.material_override = NightLighting.glow(AMBER if on else AMBER_DIM)


func _physics_process(_delta: float) -> void:
	_place_floor_spots()


## Drops the blue spot, and the painted pool on other trucks, onto whatever is below them.
func _place_floor_spots() -> void:
	if not is_inside_tree():
		return
	_place(_blue, BLUE_AHEAD)
	if not _real and _beacon.visible:
		_place(_pool, POOL_AHEAD)


func _place(spot: MeshInstance3D, ahead: float) -> void:
	if _truck.profile_index != _fitted:
		_fit()
	var frame := _truck.global_transform
	var at := frame * Vector3(0, 0, _front - ahead)
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at + Vector3.DOWN * 2.0)
	query.exclude = [_truck.get_rid()]
	var hit := _truck.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		spot.hide()
		return
	spot.show()
	var normal: Vector3 = hit.normal
	var forward := (-frame.basis.z).slide(normal).normalized()
	if forward.is_zero_approx():
		forward = Vector3.FORWARD
	var right := forward.cross(normal).normalized()
	spot.global_transform = Transform3D(Basis(right, normal, -forward), hit.position + normal * 0.02)
