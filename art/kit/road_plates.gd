extends Node3D
## Steel road plates on the way from a pickup to a drop at the outdoor yards. They sit flush on
## the slab with no collider, so they never bump the truck or its load, and are there in all
## weather at the same seeded spots. Rain makes them wet and slippery (see Rain and WetGround).

const Kit := preload("res://art/kit/service_kit.gd")
const PlateShader := preload("res://art/shaders/road_plate.gdshader")

const NODE := &"RoadPlates"
const SITES := ["juniper", "granite", "port_mason"]
const PLATES := 2
const SIZE := Vector2(2.4, 1.5)
# Clear space between a plate or puddle and any pickup or drop, in metres.
const WORK_CLEARANCE := 2.0
# Ray mask: course structure and movable scenery.
const GROUND_MASK := 1 | 16

static var _last: WeakRef

## Where each plate is: [centre, yaw], once placed.
var spots: Array = []
var placed := false
var wet := false
var _pickups: Array = []
var _drops: Array = []
var _rng := RandomNumberGenerator.new()
var _tries := 0


## Plates on the site under `root` for a shift at `site`, or none when the site has no plates.
## The seed picks the spots, so a restart or a change of weather puts them in the same places.
static func apply(root: Node3D, site: String, pickups: Array, drops: Array, seed_value: int, is_wet: bool) -> void:
	clear(root)
	if root == null or site not in SITES:
		return
	var plates := new()
	plates.name = NODE
	plates.wet = is_wet
	plates._pickups = pickups.duplicate()
	plates._drops = drops.duplicate()
	plates._rng.seed = seed_value
	root.add_child(plates)
	_last = weakref(root)


## Removes the plates from `root` and from the last site that had them.
static func clear(root: Node3D) -> void:
	var last: Node = _last.get_ref() if _last != null else null
	for site: Node in [root, last]:
		if site == null or not is_instance_valid(site):
			continue
		var old := site.get_node_or_null(NodePath(NODE))
		if old != null:
			site.remove_child(old)
			old.queue_free()
	_last = null


static func of(root: Node) -> Node3D:
	return root.get_node_or_null(NodePath(NODE)) as Node3D if root != null else null


func _physics_process(_delta: float) -> void:
	if not placed:
		_place()


func _place() -> void:
	var space := get_world_3d().direct_space_state
	_tries += 1
	var work := _pickups + _drops
	if not work.is_empty() and ground(space, work[0] + Vector3.UP * 0.5).is_empty() and _tries < 10:
		return
	placed = true
	set_physics_process(false)
	var paint := ShaderMaterial.new()
	paint.shader = PlateShader
	paint.set_shader_parameter("wetness", 1.0 if wet else 0.0)
	var mesh := Kit.bevel_box_mesh(Vector3(SIZE.x, 0.024, SIZE.y), 0.005)
	var reach := SIZE.length() * 0.5
	var taken: Array[Vector3] = []
	for attempt: int in 40:
		if spots.size() >= PLATES or _pickups.is_empty() or _drops.is_empty():
			break
		var from: Vector3 = _pickups[_rng.randi() % _pickups.size()]
		var to: Vector3 = _drops[_rng.randi() % _drops.size()]
		var along := (to - from) * Vector3(1, 0, 1)
		if along.length() < 2.0 * (WORK_CLEARANCE + reach):
			continue
		var side := Vector3(-along.z, 0, along.x).normalized()
		var at := from.lerp(to, _rng.randf_range(0.3, 0.7)) + side * _rng.randf_range(-0.6, 0.6)
		var floor_y: Variant = clear_spot(space, at, reach, taken, work)
		if floor_y == null:
			continue
		at.y = floor_y
		taken.append(Vector3(at.x, reach, at.z))
		var yaw := atan2(along.x, along.z)
		var plate := MeshInstance3D.new()
		plate.name = "RoadPlate"
		plate.mesh = mesh
		plate.material_override = paint
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(plate)
		# The plate's top sits 2 cm proud of the slab, just over any floor paint; tires ride on
		# the slab under it.
		plate.global_transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * 0.008)
		spots.append([at, yaw])


## Plates as taken spots for puddles: x and z with the clear radius in y.
func taken_spots() -> Array[Vector3]:
	var taken: Array[Vector3] = []
	for spot: Array in spots:
		taken.append(Vector3(spot[0].x, SIZE.length() * 0.5, spot[0].z))
	return taken


## The floor height at a spot that is flat, on open ground and clear of the work and other
## puddles and plates, or null. Taken spots hold their clear radius in y.
static func clear_spot(space: PhysicsDirectSpaceState3D, at: Vector3, radius: float, taken: Array[Vector3],
		work: Array, dip := false) -> Variant:
	var flat := Vector2(at.x, at.z)
	for point: Vector3 in work:
		if flat.distance_to(Vector2(point.x, point.z)) < WORK_CLEARANCE + radius:
			return null
	for other: Vector3 in taken:
		if flat.distance_to(Vector2(other.x, other.z)) < other.y + radius + 0.6:
			return null
	var centre := ground(space, at, dip)
	if centre.is_empty():
		return null
	var height: float = centre.position.y
	for angle: int in 8:
		var edge := at + Vector3(radius + 0.25, 0, 0).rotated(Vector3.UP, angle * PI * 0.25)
		var hit := ground(space, edge, dip)
		if hit.is_empty():
			return null
		var rise: float = hit.position.y - height
		# Flat ground, or with `dip` a hollow whose edges rise a little around the water.
		if absf(rise) > 0.02 and not (dip and rise > -0.01 and rise < 0.08):
			return null
	return height


## A ray down onto open floor: a static body near ground level with a level face. `dip` also
## takes gently sloping ground a little higher or lower, like a yard's ruts.
static func ground(space: PhysicsDirectSpaceState3D, at: Vector3, dip := false) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, 3.0, at.z), Vector3(at.x, -1.0, at.z), GROUND_MASK)
	var hit := space.intersect_ray(query)
	if hit.is_empty() or not hit.collider is StaticBody3D:
		return {}
	if dip:
		if hit.normal.y < 0.97 or absf(hit.position.y) > 0.35:
			return {}
	elif hit.normal.y < 0.995 or absf(hit.position.y) > 0.06:
		return {}
	return hit
