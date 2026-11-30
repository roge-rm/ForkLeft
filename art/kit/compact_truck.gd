extends RefCounted
## Compact electric: rounded yellow shell, cream guard flowing into the hip panels,
## dark cowl and upholstered seat. Authored in true truck metres; the model node undoes
## the profile scale that truck_art.gd puts on all bodywork. Wheels and mast are not scaled.

const Kit := preload("res://art/kit/service_kit.gd")
const YELLOW := Kit.ENAMEL
const CREAM := Kit.ENAMEL_CREAM
const DARK := Kit.MAST
const LAMP := Color("F4E9C8")

# Hub centres (z, y) and arch openings in truck metres. Ground is at y = -0.437.
const FRONT_HUB := Vector2(-0.61, -0.157)
const FRONT_ARCH := Vector2(-0.61, -0.10)
const FRONT_ARCH_RADIUS := 0.33
# Clears the rear tire at full lock with the axle rolled.
const REAR_ARCH := Vector2(0.61, -0.17)
const REAR_ARCH_RADIUS := 0.28
const SHELL_OUTER := 0.55
const SHELL_INNER := 0.25
const BOTTOM := -0.29
const DECK := 0.42
const TAIL := 0.88


static func build(parent: Node3D, art_scale: Vector3) -> Node3D:
	var model := Node3D.new()
	model.name = "CompactElectric"
	model.scale = Vector3.ONE / art_scale
	parent.add_child(model)
	_build_body(model)
	_build_guard(model)
	return model


static func _build_body(model: Node3D) -> void:
	var b := Kit.Builder.new()
	for side: float in [-1.0, 1.0]:
		_side(b, _shell_outline(), side, SHELL_INNER, SHELL_OUTER, YELLOW, 0.07, 0.0)
		# Fender lip over the drive tire, running down into the shell behind it.
		var lip := _arc_band(FRONT_ARCH, 0.34, 0.05, -15.0, 65.0)
		_side(b, lip, side, 0.39, 0.645, YELLOW, 0.022, 0.01)
		# Cream hip panel under the guard's rear post.
		var hip := _outline([Vector3(-0.08, 0.035, 0), Vector3(0.04, DECK + 0.006, 0.1),
			Vector3(0.54, DECK + 0.006, 0.05), Vector3(0.54, 0.12, 0), Vector3(0.0, 0.03, 0)])
		_side(b, hip, side, 0.30, 0.625, CREAM, 0.05, 0.0)
		# Rubber step, door handle and tail lamp.
		b.box(Vector3(side * 0.53, 0.053, -0.19), Vector3(0.19, 0.022, 0.2), DARK, 0.006)
		for z: float in [-0.25, -0.20, -0.15]:
			b.box(Vector3(side * 0.53, 0.066, z), Vector3(0.17, 0.006, 0.012), Kit.STEEL, 0.0)
		b.box(Vector3(side * (SHELL_OUTER - 0.002), 0.26, 0.74), Vector3(0.012, 0.085, 0.045), DARK, 0.004)
		b.box(Vector3(side * 0.42, 0.31, TAIL), Vector3(0.11, 0.05, 0.016), Kit.TIP, 0.005)
		b.box(Vector3(side * 0.42, 0.31, TAIL - 0.004), Vector3(0.13, 0.068, 0.012), DARK, 0.004)
	# Centre core between the shells, narrow enough for the rear tires at full lock.
	var core := _outline([Vector3(-0.33, BOTTOM + 0.01, 0), Vector3(-0.33, 0.05, 0), Vector3(0.36, 0.06, 0.05),
		Vector3(0.46, DECK, 0.08), Vector3(TAIL, DECK, 0.13), Vector3(TAIL, -0.10, 0.05),
		Vector3(0.64, -0.22, 0.04), Vector3(0.40, BOTTOM + 0.01, 0)])
	_side(b, core, 1.0, -0.27, 0.27, YELLOW)
	# Grille slots and tow pin in the counterweight.
	for y: float in [0.02, 0.06, 0.10]:
		b.box(Vector3(0, y, TAIL + 0.002), Vector3(0.30, 0.016, 0.012), DARK, 0.0)
	b.cylinder(Vector3(0, -0.13, TAIL + 0.02), 0.035, 0.07, Kit.STEEL, 0.0, Basis(Vector3.RIGHT, PI * 0.5), 10)
	b.box(Vector3(0, -0.13, TAIL + 0.005), Vector3(0.16, 0.10, 0.02), DARK, 0.008)

	# Step riser, floor and cowl.
	b.box(Vector3(0, 0.14, -0.205), Vector3(0.84, 0.22, 0.25), DARK, 0.02)
	b.box(Vector3(0, 0.252, -0.43), Vector3(0.82, 0.035, 0.52), DARK, 0.01)
	for z: float in [-0.56, -0.50, -0.44, -0.38, -0.32, -0.26]:
		b.box(Vector3(0, 0.272, z), Vector3(0.56, 0.006, 0.018), Kit.HOSE, 0.0)
	var cowl := _outline([Vector3(-0.71, 0.22, 0), Vector3(-0.67, 0.44, 0.08), Vector3(-0.60, 0.575, 0.08),
		Vector3(-0.50, 0.56, 0.05), Vector3(-0.565, 0.27, 0.03)])
	_side(b, cowl, 1.0, -0.40, 0.40, DARK, 0.05, 0.05)
	var hood := _outline([Vector3(-0.62, 0.54, 0), Vector3(-0.58, 0.64, 0.035), Vector3(-0.49, 0.62, 0.03),
		Vector3(-0.50, 0.54, 0)])
	_side(b, hood, 1.0, -0.17, 0.17, Kit.SEAT, 0.03, 0.03)
	b.box(Vector3(0, 0.625, -0.545), Vector3(0.20, 0.006, 0.07), Kit.INK_LIGHT, 0.0,
		Basis(Vector3.RIGHT, -0.22))
	var column := Basis(Vector3.RIGHT, 0.86)
	b.cylinder(Vector3(0, 0.59, -0.47), 0.03, 0.17, DARK, 0.0, column, 12)
	b.ring(Vector3(0, 0.635, -0.40), 0.14, 0.028, Kit.SEAT, column)
	b.cylinder(Vector3(0, 0.632, -0.403), 0.05, 0.04, Kit.SEAT, 0.0, column, 12)
	b.box(Vector3(0, 0.635, -0.40), Vector3(0.27, 0.018, 0.03), Kit.SEAT, 0.008, column)
	b.cylinder(Vector3(0.10, 0.66, -0.37), 0.016, 0.06, Kit.SEAT, 0.0, column, 8)
	for i: int in 4:
		var x := 0.19 + i * 0.05
		b.cylinder(Vector3(x, 0.60, -0.48), 0.009, 0.11, Kit.STEEL, 0.0, column, 8)
		b.box(Vector3(x, 0.637, -0.437), Vector3(0.03, 0.04, 0.038), Kit.TIP if i == 0 else Kit.SEAT, 0.008, column)

	_build_seat(b)
	b.build(model, "Body")


static func _build_seat(b: Kit.Builder) -> void:
	b.box(Vector3(0, 0.21, 0.165), Vector3(0.62, 0.30, 0.56), DARK, 0.03)
	var cushion := _outline([Vector3(-0.13, 0.36, 0), Vector3(-0.15, 0.428, 0.035), Vector3(0.31, 0.44, 0.03),
		Vector3(0.33, 0.36, 0)])
	_side(b, cushion, 1.0, -0.235, 0.235, Kit.SEAT, 0.045, 0.045)
	var back := _outline([Vector3(0.29, 0.42, 0.03), Vector3(0.35, 0.93, 0.07), Vector3(0.46, 0.94, 0.05),
		Vector3(0.43, 0.42, 0.03)])
	_side(b, back, 1.0, -0.235, 0.235, Kit.SEAT, 0.05, 0.05)
	for side: float in [-1.0, 1.0]:
		var bolster := _outline([Vector3(-0.12, 0.40, 0), Vector3(-0.13, 0.462, 0.03), Vector3(0.30, 0.47, 0.03),
			Vector3(0.31, 0.40, 0)])
		_side(b, bolster, side, 0.16, 0.245, Kit.SEAT.lightened(0.04), 0.03, 0.02)
		var wing := _outline([Vector3(0.27, 0.48, 0.03), Vector3(0.315, 0.86, 0.05), Vector3(0.40, 0.86, 0.03),
			Vector3(0.36, 0.48, 0)])
		_side(b, wing, side, 0.17, 0.25, Kit.SEAT.lightened(0.04), 0.03, 0.02)
		var arm := _band(_path([Vector3(0.38, 0.60, 0), Vector3(0.05, 0.60, 0.07), Vector3(0.0, 0.45, 0)]),
			func(_p: Vector2) -> float: return 0.05)
		_side(b, arm, side, 0.25, 0.30, Kit.SEAT, 0.02, 0.02)
		b.box(Vector3(side * 0.252, 0.405, 0.06), Vector3(0.02, 0.05, 0.045), Kit.TIP, 0.004)


static func _build_guard(model: Node3D) -> void:
	var b := Kit.Builder.new()
	# One cream frame per side: rear post out of the hip panel, roof rail, leaning front post.
	var frame := _path([Vector3(0.45, 0.24, 0), Vector3(0.465, 1.445, 0.16), Vector3(-0.475, 1.445, 0.13),
		Vector3(-0.375, 0.11, 0)])
	var width := func(p: Vector2) -> float:
		if p.x > 0.3:
			return lerpf(0.17, 0.085, smoothstep(0.38, 0.74, p.y))
		return 0.075
	var outline := _band(frame, width)
	for side: float in [-1.0, 1.0]:
		_side(b, outline, side, 0.44, 0.51, CREAM, 0.024, 0.024)
		# Work lamp on the front corner and mirror on the left post.
		b.box(Vector3(side * 0.40, 1.375, -0.50), Vector3(0.10, 0.085, 0.075), DARK, 0.015)
		b.box(Vector3(side * 0.40, 1.375, -0.539), Vector3(0.075, 0.062, 0.01), LAMP, 0.003)
	b.box(Vector3(-0.53, 1.13, -0.42), Vector3(0.10, 0.025, 0.025), DARK, 0.006)
	b.box(Vector3(-0.585, 1.13, -0.42), Vector3(0.022, 0.15, 0.10), DARK, 0.008, Basis(Vector3.UP, -0.3))
	for z: float in [-0.475, 0.465]:
		b.box(Vector3(0, 1.445, z), Vector3(1.0, 0.065, 0.075), CREAM, 0.024)
	for x: float in [-0.27, -0.09, 0.09, 0.27]:
		b.box(Vector3(x, 1.452, -0.005), Vector3(0.045, 0.035, 0.93), CREAM, 0.01)
	b.cylinder(Vector3(0, 1.49, -0.475), 0.05, 0.026, DARK)
	b.cylinder(Vector3(0, 1.535, -0.475), 0.042, 0.07, Kit.TIP)
	b.cylinder(Vector3(0, 1.575, -0.475), 0.036, 0.01, DARK)
	b.build(model, "Guard")


## Side outline of the yellow shell, both arches cut out.
static func _shell_outline() -> PackedVector2Array:
	var corners: Array = _arc(FRONT_ARCH, FRONT_ARCH_RADIUS, 125.2, 64.9)
	# The rear corner turns in above the steer tire rather than tapering to an edge.
	const TAIL_FOOT := -0.03
	# The top line climbs under the cream hip panel to the counterweight deck.
	corners.append_array([Vector3(-0.02, 0.05, 0.08), Vector3(0.43, 0.24, 0.1), Vector3(0.54, DECK, 0.08),
		Vector3(TAIL, DECK, 0.13), Vector3(TAIL, TAIL_FOOT, 0.05)])
	var rear_start := rad_to_deg(asin(sqrt(REAR_ARCH_RADIUS ** 2 - (TAIL_FOOT - REAR_ARCH.y) ** 2) / REAR_ARCH_RADIUS))
	var rear_end := -rad_to_deg(acos((BOTTOM - REAR_ARCH.y) / REAR_ARCH_RADIUS))
	corners.append_array(_arc(REAR_ARCH, REAR_ARCH_RADIUS, rear_start, rear_end))
	return _outline(corners)


## Points on a circle around `centre` (z, y), angles in degrees from straight up towards +z.
static func _arc(centre: Vector2, radius: float, from: float, to: float) -> Array:
	var points: Array = []
	var steps := maxi(2, ceili(absf(to - from) / 7.5))
	for i: int in steps + 1:
		var angle := deg_to_rad(lerpf(from, to, float(i) / steps))
		points.append(Vector3(centre.x + radius * sin(angle), centre.y + radius * cos(angle), 0.0))
	return points


## Curved strip `width` wide following a circle, as a closed outline.
static func _arc_band(centre: Vector2, radius: float, width: float, from: float, to: float) -> PackedVector2Array:
	var path := PackedVector2Array()
	for point: Vector3 in _arc(centre, radius, from, to):
		path.append(Vector2(point.x, point.y))
	return _band(path, func(_p: Vector2) -> float: return width)


## Open path through `corners`, each Vector3(z, y, fillet radius).
static func _path(corners: Array) -> PackedVector2Array:
	return _fillet(corners, false)


## Closed outline through `corners`, each Vector3(z, y, fillet radius).
static func _outline(corners: Array) -> PackedVector2Array:
	return _fillet(corners, true)


static func _fillet(corners: Array, closed: bool) -> PackedVector2Array:
	var points := PackedVector2Array()
	var count := corners.size()
	for i: int in count:
		var corner: Vector3 = corners[i]
		var at := Vector2(corner.x, corner.y)
		var ends := not closed and (i == 0 or i == count - 1)
		if corner.z <= 0.0 or ends:
			points.append(at)
			continue
		var before: Vector3 = corners[(i - 1 + count) % count]
		var after: Vector3 = corners[(i + 1) % count]
		var to_before := Vector2(before.x, before.y) - at
		var to_after := Vector2(after.x, after.y) - at
		var u := to_before.normalized()
		var v := to_after.normalized()
		var half := acos(clampf(u.dot(v), -1.0, 1.0)) * 0.5
		if half > PI * 0.5 - 0.01:
			points.append(at)
			continue
		var reach := minf(corner.z / tan(half), 0.45 * minf(to_before.length(), to_after.length()))
		var radius := reach * tan(half)
		var centre := at + (u + v).normalized() * radius / sin(half)
		var start := (at + u * reach - centre).angle()
		var sweep := wrapf((at + v * reach - centre).angle() - start, -PI, PI)
		var steps := maxi(2, ceili(absf(sweep) / (PI / 14.0)))
		for s: int in steps + 1:
			points.append(centre + Vector2.from_angle(start + sweep * s / steps) * radius)
	return points


## Closed outline of a strip along `path`, `width` given per point.
static func _band(path: PackedVector2Array, width: Callable) -> PackedVector2Array:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i: int in path.size():
		var ahead := path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
		var normal := ahead.normalized().orthogonal()
		var half: float = width.call(path[i]) * 0.5
		left.append(path[i] + normal * half)
		right.append(path[i] - normal * half)
	right.reverse()
	return left + right


## Solid made by pushing a (z, y) outline across x from `inner` to `outer`, mirrored by
## `side`. `round_outer` and `round_inner` round the edges on each face.
static func _side(b: Kit.Builder, outline: PackedVector2Array, side: float, inner: float, outer: float,
		colour: Color, round_outer := 0.0, round_inner := 0.0) -> void:
	var lo := inner * side
	var hi := outer * side
	var round_lo := round_inner
	var round_hi := round_outer
	if lo > hi:
		var swap := lo
		lo = hi
		hi = swap
		round_lo = round_outer
		round_hi = round_inner
	b.add(extrude(outline, lo, hi, round_lo, round_hi), Transform3D.IDENTITY, colour)


## Mesh of a (z, y) outline extruded along x from `x0` to `x1`, with rounded edges on each face.
static func extrude(outline: PackedVector2Array, x0: float, x1: float, round0 := 0.0, round1 := 0.0) -> ArrayMesh:
	var points := outline.duplicate()
	var area := 0.0
	for i: int in points.size():
		area += points[i].cross(points[(i + 1) % points.size()])
	if area < 0.0:
		points.reverse()
	var count := points.size()
	# Outward normals and mitred inset directions per point.
	var normals := PackedVector2Array()
	var insets := PackedVector2Array()
	for i: int in count:
		var before := (points[i] - points[(i - 1 + count) % count]).normalized()
		var after := (points[(i + 1) % count] - points[i]).normalized()
		var n0 := Vector2(before.y, -before.x)
		var n1 := Vector2(after.y, -after.x)
		var normal := (n0 + n1).normalized()
		normals.append(normal)
		insets.append(-normal / maxf(0.5, normal.dot(n1)))
	# Rings across x: [x, inset, x weight of the normal].
	var rings: Array[Vector3] = []
	var steps := 4
	if round0 > 0.0:
		for s: int in steps + 1:
			var a := PI * 0.5 * (1.0 - float(s) / steps)
			rings.append(Vector3(x0 + round0 - round0 * sin(a), round0 - round0 * cos(a), -sin(a)))
	else:
		rings.append(Vector3(x0, 0, 0))
	if round1 > 0.0:
		for s: int in steps + 1:
			var a := PI * 0.5 * float(s) / steps
			rings.append(Vector3(x1 - round1 + round1 * sin(a), round1 - round1 * cos(a), sin(a)))
	else:
		rings.append(Vector3(x1, 0, 0))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(i: int, ring: Vector3) -> Vector3:
		var p := points[i] + insets[i] * ring.y
		return Vector3(ring.x, p.y, p.x)
	var normal_at := func(i: int, ring: Vector3) -> Vector3:
		var flat := normals[i] * sqrt(maxf(0.0, 1.0 - ring.z * ring.z))
		return Vector3(ring.z, flat.y, flat.x).normalized()
	for r: int in rings.size() - 1:
		for i: int in count:
			var j := (i + 1) % count
			var quad: Array[Vector3] = [at.call(i, rings[r]), at.call(j, rings[r]), at.call(j, rings[r + 1]),
				at.call(i, rings[r + 1])]
			var shade: Array[Vector3] = [normal_at.call(i, rings[r]), normal_at.call(j, rings[r]),
				normal_at.call(j, rings[r + 1]), normal_at.call(i, rings[r + 1])]
			_face(tool, quad, shade, [0, 1, 2])
			_face(tool, quad, shade, [0, 2, 3])
	# Flat caps on both faces.
	for end: int in [0, rings.size() - 1]:
		var ring := rings[end]
		var cap := PackedVector2Array()
		for i: int in count:
			cap.append(points[i] + insets[i] * ring.y)
		var facing := Vector3.LEFT if end == 0 else Vector3.RIGHT
		# Tight corners can fold the inset outline over itself; clip it clean first.
		var pieces: Array[PackedVector2Array] = [cap]
		if Geometry2D.triangulate_polygon(cap).is_empty():
			pieces = Geometry2D.offset_polygon(cap, 0.0002)
		for piece: PackedVector2Array in pieces:
			var flat: Array[Vector3] = []
			var flat_shade: Array[Vector3] = []
			for p: Vector2 in piece:
				flat.append(Vector3(ring.x, p.y, p.x))
				flat_shade.append(facing)
			var triangles := Geometry2D.triangulate_polygon(piece)
			for t: int in range(0, triangles.size(), 3):
				_face(tool, flat, flat_shade, [triangles[t], triangles[t + 1], triangles[t + 2]])
	tool.index()
	return tool.commit()


## Revolves a closed (radius, y) outline around local Y.
static func lathe(outline: PackedVector2Array, sides := 28) -> ArrayMesh:
	var points := outline.duplicate()
	var area := 0.0
	for i: int in points.size():
		area += points[i].cross(points[(i + 1) % points.size()])
	if area < 0.0:
		points.reverse()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in points.size():
		var a := points[i]
		var c := points[(i + 1) % points.size()]
		var along := (c - a).normalized()
		var out := Vector2(along.y, -along.x)
		for s: int in sides:
			var t0 := TAU * s / sides
			var t1 := TAU * (s + 1) / sides
			var quad: Array[Vector3] = [Vector3(a.x * cos(t0), a.y, a.x * sin(t0)), Vector3(c.x * cos(t0), c.y, c.x * sin(t0)),
				Vector3(c.x * cos(t1), c.y, c.x * sin(t1)), Vector3(a.x * cos(t1), a.y, a.x * sin(t1))]
			var n0 := Vector3(out.x * cos(t0), out.y, out.x * sin(t0))
			var n1 := Vector3(out.x * cos(t1), out.y, out.x * sin(t1))
			var shade: Array[Vector3] = [n0, n0, n1, n1]
			_face(tool, quad, shade, [0, 1, 2])
			_face(tool, quad, shade, [0, 2, 3])
	tool.index()
	return tool.commit()


## Adds one triangle of `corners`, wound clockwise when seen from outside.
static func _face(tool: SurfaceTool, corners: Array[Vector3], shade: Array[Vector3], pick: Array) -> void:
	var p0: Vector3 = corners[pick[0]]
	var p1: Vector3 = corners[pick[1]]
	var p2: Vector3 = corners[pick[2]]
	var facing: Vector3 = shade[pick[0]] + shade[pick[1]] + shade[pick[2]]
	var cross := (p1 - p0).cross(p2 - p0)
	if cross.length_squared() < 1e-14:
		return
	var order := pick if cross.dot(facing) < 0.0 else [pick[0], pick[2], pick[1]]
	for index: int in order:
		var p: Vector3 = corners[index]
		tool.set_normal(shade[index])
		tool.set_uv(Vector2(p.x + p.z, p.y))
		tool.add_vertex(p)


## Lugged tire with a recessed cream rim and dark hub. The wheel axle is local Y.
static func tire(radius: float, width: float) -> Kit.Builder:
	var b := Kit.Builder.new()
	var half := width * 0.5
	var bore := radius * 0.6
	var body := _outline([Vector3(bore, -half, 0), Vector3(radius * 0.92, -half, 0.035),
		Vector3(radius * 0.92, half, 0.035), Vector3(bore, half, 0)])
	b.add(lathe(body, 32), Transform3D.IDENTITY, Kit.TIRE)
	var lugs := 22
	for lug: int in lugs:
		for row: float in [-1.0, 1.0]:
			var turn := Basis(Vector3.UP, TAU * (lug + (0.5 if row > 0.0 else 0.0)) / lugs)
			var slant := Basis(Vector3.RIGHT, row * 0.35)
			var depth := radius * 0.1
			b.box(turn * Vector3(radius - depth * 0.5, row * width * 0.25, 0),
				Vector3(depth, width * 0.47, radius * 0.19), Kit.TIRE.lightened(0.05), 0.01, turn * slant)
	# Rim dished in from the sidewall, then the hub plate and cap.
	var rim := _outline([Vector3(bore + 0.004, -half + 0.012, 0), Vector3(bore + 0.004, half - 0.012, 0),
		Vector3(bore - 0.02, half - 0.02, 0), Vector3(radius * 0.33, half - 0.045, 0.01),
		Vector3(radius * 0.33, -half + 0.045, 0.01), Vector3(bore - 0.02, -half + 0.02, 0)])
	b.add(lathe(rim, 28), Transform3D.IDENTITY, CREAM)
	b.cylinder(Vector3.ZERO, radius * 0.33, width - 0.085, DARK, 0.0, Basis.IDENTITY, 18)
	b.cylinder(Vector3.ZERO, radius * 0.15, width - 0.03, DARK.lightened(0.08), 0.0, Basis.IDENTITY, 12)
	for face: float in [-1.0, 1.0]:
		for bolt: int in 6:
			var angle := TAU * bolt / 6.0
			var at := Vector3(cos(angle) * radius * 0.24, face * (half - 0.04), sin(angle) * radius * 0.24)
			b.cylinder(at, radius * 0.035, 0.016, Kit.STEEL, 0.0, Basis.IDENTITY, 6)
	return b


## Compact mast parts: twin-channel uprights, head tie, inner stage, rounded load grille.
## Returns [outer, inner, grille] holders.
static func build_mast(rails: Node3D, inner_rails: Node3D, carriage: Node3D) -> Array[Node3D]:
	var outer := Kit.Builder.new()
	var inner := Kit.Builder.new()
	var height := 1.92
	for side: float in [-1.0, 1.0]:
		outer.box(Vector3(side * 0.445, height * 0.5, -0.02), Vector3(0.115, height, 0.115), DARK, 0.02)
		outer.box(Vector3(side * 0.445, height * 0.5, -0.079), Vector3(0.05, height - 0.06, 0.006), Kit.HOSE, 0.0)
		outer.box(Vector3(side * 0.445, 0.1, 0.039), Vector3(0.05, 0.12, 0.006), Kit.TIP)
		outer.cylinder(Vector3(side * 0.46, 0.80, 0.075), 0.035, 1.5, Kit.STEEL)
		outer.cylinder(Vector3(side * 0.46, 0.06, 0.075), 0.05, 0.08, DARK)
		outer.cylinder(Vector3(side * 0.51, 0.55, 0.08), 0.016, 0.95, Kit.HOSE, 0.0, Basis.IDENTITY, 6)
		outer.cylinder(Vector3(side * 0.40, 0.62, 0.13), 0.03, 0.18, Kit.STEEL, 0.0, Basis(Vector3.RIGHT, PI * 0.5), 8)
		inner.box(Vector3(side * 0.355, 0.83, -0.03), Vector3(0.075, 1.60, 0.095), DARK.darkened(0.15), 0.016)
		inner.box(Vector3(side * 0.355, 0.83, -0.079), Vector3(0.03, 1.54, 0.006), DARK.lightened(0.12), 0.0)
		inner.cylinder(Vector3(side * 0.29, 1.60, -0.05), 0.055, 0.05, Kit.STEEL, 0.0, Basis(Vector3.FORWARD, PI * 0.5), 12)
	outer.box(Vector3(0, height - 0.04, -0.02), Vector3(1.0, 0.08, 0.12), DARK, 0.02)
	outer.box(Vector3(0, 0.03, 0.0), Vector3(0.78, 0.06, 0.09), DARK, 0.015)
	inner.box(Vector3(0, 1.60, -0.03), Vector3(0.78, 0.06, 0.08), DARK.darkened(0.15), 0.015)
	var grille := Kit.Builder.new()
	var frame := _path([Vector3(-0.50, 0.03, 0), Vector3(-0.50, 0.84, 0.14), Vector3(0.50, 0.84, 0.14),
		Vector3(0.50, 0.03, 0)])
	var flip := Basis(Vector3.UP, PI * 0.5)
	grille.add(extrude(_band(frame, func(_p: Vector2) -> float: return 0.06), 0.08, 0.13, 0.015, 0.015),
		Transform3D(flip, Vector3.ZERO), DARK)
	for y: float in [0.38, 0.56]:
		grille.box(Vector3(0, y, -0.105), Vector3(0.96, 0.035, 0.04), DARK, 0.008)
	for x: float in [-0.33, -0.165, 0.0, 0.165, 0.33]:
		grille.box(Vector3(x, 0.60, -0.105), Vector3(0.026, 0.46, 0.03), DARK, 0.006)
	for side: float in [-1.0, 1.0]:
		grille.box(Vector3(side * 0.29, 0.30, -0.05), Vector3(0.06, 0.06, 0.04), DARK, 0.01)
	var made: Array[Node3D] = [outer.build(rails, "CompactArt"), inner.build(inner_rails, "CompactArt"),
		grille.build(carriage, "LoadGuard")]
	return made


## Orange fork: blade tapering to the tip, rounded heel and shank. Sized to the tine box.
static func fork(size: Vector3) -> Kit.Builder:
	var heel := size.z * 0.5
	var top := size.y * 0.5
	# The shank face lines up with the front of the load grille.
	var shank := heel - 0.08
	var blade := _outline([Vector3(-heel, top, 0), Vector3(shank, top, 0.035), Vector3(shank, 0.42, 0.012),
		Vector3(shank + 0.07, 0.42, 0.012), Vector3(shank + 0.07, -top, 0.045), Vector3(-heel + 0.36, -top, 0.1),
		Vector3(-heel, top - 0.017, 0)])
	var b := Kit.Builder.new()
	b.add(extrude(blade, -size.x * 0.5, size.x * 0.5, 0.01, 0.01), Transform3D.IDENTITY, Kit.TIP)
	return b
