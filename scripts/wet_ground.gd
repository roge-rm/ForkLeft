extends RefCounted
## Tire grip on a rained-on site. Rain sets one of these as the RAIN meta on the site's ground
## bodies, and the truck multiplies its ground grip by grip_at() under each tire. Painted lines
## and road plates are kept as flat triangles in world space, bucketed in CELL-metre squares.
## Puddles are ellipses kept the same way; a tire in one loses a little more grip.

const RAIN := &"rain"
# Grip multipliers in rain. Dry concrete grips at 0.95 in Truck._ground_grip.
const CONCRETE := 0.93
const PAINT := 0.72
const STEEL := 0.66
const GRAVEL := 0.92
const MUD := 0.85
# Standing water on top of whatever is under it, never below PUDDLE_FLOOR in all.
const PUDDLE := 0.8
const PUDDLE_FLOOR := 0.6
const CELL := 2.0
# How far above or below a paint or plate surface a contact still counts as on it, in metres.
const REACH := 0.06

var _cells := {}
var _puddles := {}


## Adds a flat triangle at height y with its own grip multiplier.
func add_triangle(a: Vector2, b: Vector2, c: Vector2, y: float, grip: float) -> void:
	var low := Vector2i((a.min(b).min(c) / CELL).floor())
	var high := Vector2i((a.max(b).max(c) / CELL).floor())
	var entry := [PackedVector2Array([a, b, c]), y, grip]
	for x: int in range(low.x, high.x + 1):
		for z: int in range(low.y, high.y + 1):
			var key := Vector2i(x, z)
			if not _cells.has(key):
				_cells[key] = []
			_cells[key].append(entry)


## Adds a rectangle on the ground, `size` across x and z before turning by `yaw`.
func add_rect(centre: Vector3, size: Vector2, yaw: float, grip: float) -> void:
	var corners: Array[Vector2] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var local := Vector2(corner.x * size.x, corner.y * size.y) * 0.5
		var turned := Vector3(local.x, 0, local.y).rotated(Vector3.UP, yaw)
		corners.append(Vector2(centre.x + turned.x, centre.z + turned.z))
	add_triangle(corners[0], corners[1], corners[2], centre.y, grip)
	add_triangle(corners[0], corners[2], corners[3], centre.y, grip)


## Adds a puddle: an ellipse `size` across before turning by `yaw`, its water at height y.
func add_puddle(centre: Vector3, size: Vector2, yaw: float) -> void:
	var half := size * 0.5
	var reach := maxf(half.x, half.y)
	var low := Vector2i((Vector2(centre.x - reach, centre.z - reach) / CELL).floor())
	var high := Vector2i((Vector2(centre.x + reach, centre.z + reach) / CELL).floor())
	var entry := [Vector2(centre.x, centre.z), half, yaw, centre.y]
	for x: int in range(low.x, high.x + 1):
		for z: int in range(low.y, high.y + 1):
			var key := Vector2i(x, z)
			if not _puddles.has(key):
				_puddles[key] = []
			_puddles[key].append(entry)


## True when `at` is in standing water.
func in_puddle(at: Vector3) -> bool:
	var flat := Vector2(at.x, at.z)
	for entry: Array in _puddles.get(Vector2i((flat / CELL).floor()), []):
		if absf(at.y - entry[3]) > 0.12:
			continue
		var centre: Vector2 = entry[0]
		var local := (flat - centre).rotated(entry[2])
		var half: Vector2 = entry[1]
		if (local.x * local.x) / (half.x * half.x) + (local.y * local.y) / (half.y * half.y) <= 1.0:
			return true
	return false


## Adds the upward faces of a mesh (painted lines) at its place in the world.
func add_mesh(mesh: Mesh, surface: int, place: Transform3D, grip: float) -> void:
	var arrays := mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var count := order.size() if not order.is_empty() else points.size()
	for start: int in range(0, count - 2, 3):
		var a := place * points[order[start] if not order.is_empty() else start]
		var b := place * points[order[start + 1] if not order.is_empty() else start + 1]
		var c := place * points[order[start + 2] if not order.is_empty() else start + 2]
		if absf((b - a).cross(c - a).normalized().y) < 0.9:
			continue
		add_triangle(Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z), (a.y + b.y + c.y) / 3.0, grip)


## The grip multiplier for a tire touching `surface` at `at`.
func grip_at(at: Vector3, surface: Object) -> float:
	var grip := _surface_grip(at, surface)
	if in_puddle(at):
		grip = maxf(grip * PUDDLE, minf(grip, PUDDLE_FLOOR))
	return grip


func _surface_grip(at: Vector3, surface: Object) -> float:
	match surface.get_meta("ground", &""):
		&"gravel":
			return GRAVEL
		&"mud":
			return MUD
	if surface.get_meta("wet_paving", false):
		return 1.0
	var flat := Vector2(at.x, at.z)
	var grip := CONCRETE
	for entry: Array in _cells.get(Vector2i((flat / CELL).floor()), []):
		if absf(at.y - entry[1]) <= REACH and entry[2] < grip:
			var corners: PackedVector2Array = entry[0]
			if Geometry2D.point_is_inside_triangle(flat, corners[0], corners[1], corners[2]):
				grip = entry[2]
	return grip


func is_empty() -> bool:
	return _cells.is_empty() and _puddles.is_empty()
