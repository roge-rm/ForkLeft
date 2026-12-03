extends RefCounted
## Floor Plan Wayfinding visual kit: palette, soft lit materials and a mesh builder that
## merges parts into one mesh per colour. Boxes given an edge width get a small bevel.
## Visual only, no collision.

const CONCRETE := Color("A8A29A")
const YARD_CONCRETE := Color("9C968D")
const IVORY := Color("EFE8D6")
const IVORY_DARK := Color("DCD3BD")
const WALL := Color("CFC8BB")
const INK := Color("23395B")
const INK_LIGHT := Color("34507A")
const INK_DEEP := Color("172640")
const ENAMEL := Color("E8B923")
const ENAMEL_CREAM := Color("EFE3C2")
const TIP := Color("F26B1D")
const TIRE := Color("1E1E1E")
const SEAT := Color("2E3034")
const MAST := Color("3A3D42")
const STEEL := Color("8A8F94")
const HOSE := Color("26282C")
const PINE := Color("D9C3A0")
const PINE_DARK := Color("BFA57C")
const CARTON := Color("C9A273")
const TAPE := Color("EFE8D6")

## Edge widths in metres, used as the bevel size. Bigger for truck parts.
const HEAVY := 0.024
const MEDIUM := 0.016
const LIGHT := 0.010

const KIT_PATH := "res://art/kit/service_kit.gd"
const SOFT := preload("res://art/shaders/soft.gdshader")
const FLOOR := preload("res://art/shaders/concrete.gdshader")

## Colours drawn as glossy enamel, and as matte rubber.
const GLOSSY: Array[Color] = [ENAMEL, ENAMEL_CREAM, TIP]
const MATTE: Array[Color] = [TIRE, SEAT, HOSE, PINE, PINE_DARK, CARTON]

static var _materials := {}
static var _paints := {}
static var _bevels := {}


static func material(colour: Color) -> ShaderMaterial:
	if not _materials.has(colour):
		var made := ShaderMaterial.new()
		made.shader = SOFT
		made.set_shader_parameter("albedo", colour)
		if colour in GLOSSY:
			made.set_shader_parameter("roughness", 0.45)
			made.set_shader_parameter("specular_amount", 0.3)
		elif colour in MATTE:
			made.set_shader_parameter("roughness", 0.92)
			made.set_shader_parameter("specular_amount", 0.2)
		_materials[colour] = made
	return _materials[colour]


## Floor paint: no height shading, so it reads as flat ink on the slab.
static func paint(colour: Color) -> ShaderMaterial:
	if not _paints.has(colour):
		var made := ShaderMaterial.new()
		made.shader = SOFT
		made.set_shader_parameter("albedo", colour)
		made.set_shader_parameter("base_shade", 1.0)
		made.set_shader_parameter("roughness", 0.85)
		made.set_shader_parameter("specular_amount", 0.1)
		_paints[colour] = made
	return _paints[colour]


static func is_paint(made: Material) -> bool:
	return made != null and _paints.values().has(made)


## Polished concrete with trowel marks and expansion joints every `joint` metres.
static func floor_material(colour: Color = CONCRETE, joint := 4.0) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = FLOOR
	made.set_shader_parameter("albedo", colour)
	made.set_shader_parameter("joint_colour", colour.darkened(0.22))
	made.set_shader_parameter("joint_size", joint)
	return made


## Stencilled text for signs, plates and painted floor numbers. `heavy` thickens the
## strokes with an outline in the same colour. Shaded text sits in the scene's light.
static func label(text: String, size: float, colour: Color, flat := false, heavy := false,
		shaded := true) -> Label3D:
	var made := Label3D.new()
	made.text = text
	made.font_size = 96
	made.pixel_size = size / 96.0
	made.modulate = colour
	made.outline_size = 10 if heavy else 0
	made.outline_modulate = colour
	made.double_sided = flat
	made.shaded = shaded
	made.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	if flat:
		made.rotation.x = -PI * 0.5
	return made


## Mounts a sign with its back against the surface at "at".
static func wall_sign(parent: Node3D, art: Builder, caption: String, at: Vector3,
		space: Vector2, size: float, yaw := 0.0) -> void:
	const PADDING := Vector2(0.20, 0.08)
	const DEPTH := 0.035
	var sign := label(caption, size, IVORY, false, false, false)
	sign.font = ThemeDB.fallback_font
	var lettering := sign.font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, sign.font_size)
	sign.pixel_size = minf(sign.pixel_size, minf((space.x - PADDING.x) / lettering.x,
		(space.y - PADDING.y) / lettering.y))
	var panel := lettering * sign.pixel_size + PADDING
	var facing := Basis(Vector3.UP, yaw)
	art.box(at + facing.z * (DEPTH * 0.5), Vector3(panel.x, panel.y, DEPTH), INK, 0.005, facing)
	sign.position = at + facing.z * (DEPTH + 0.004)
	sign.rotation.y = yaw
	sign.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	parent.add_child(sign)


## Box with chamfered edges, `bevel` metres wide, centred on the origin. Cached by size.
static func bevel_box_mesh(size: Vector3, bevel: float) -> ArrayMesh:
	var key := Vector4(size.x, size.y, size.z, bevel)
	if _bevels.has(key):
		return _bevels[key]
	var half := size * 0.5
	var inset := half - Vector3.ONE * bevel
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	# Corner point on the face across axis `a`, for the corner with signs `s`.
	var corner := func(s: Vector3, a: int) -> Vector3:
		var p := inset * s
		p[a] = half[a] * s[a]
		return p
	for a: int in 3:
		var b := (a + 1) % 3
		var c := (a + 2) % 3
		for sa: float in [-1.0, 1.0]:
			# Main face across axis a.
			var quad: Array[Vector3] = []
			for signs: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var s := Vector3.ZERO
				s[a] = sa
				s[b] = signs.x
				s[c] = signs.y
				quad.append(corner.call(s, a))
			_quad(tool, quad, axes[a] * sa)
			# Edge face between the faces across a and b, running along c.
			for sb: float in [-1.0, 1.0]:
				var edge: Array[Vector3] = []
				for step: Array in [[-1.0, a], [1.0, a], [1.0, b], [-1.0, b]]:
					var s := Vector3.ZERO
					s[a] = sa
					s[b] = sb
					s[c] = step[0]
					edge.append(corner.call(s, step[1]))
				_quad(tool, edge, (axes[a] * sa + axes[b] * sb).normalized())
	# Corner triangles.
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				var s := Vector3(x, y, z)
				_triangle(tool, corner.call(s, 0), corner.call(s, 1), corner.call(s, 2), s.normalized())
	# Indexed like the primitive meshes, so append_from keeps every triangle when they mix.
	tool.index()
	var made := tool.commit()
	_bevels[key] = made
	return made


static func _quad(tool: SurfaceTool, points: Array[Vector3], normal: Vector3) -> void:
	_triangle(tool, points[0], points[1], points[2], normal)
	_triangle(tool, points[0], points[2], points[3], normal)


## Adds one flat triangle, wound clockwise when seen from the side `normal` points to.
static func _triangle(tool: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, normal: Vector3) -> void:
	if (p1 - p0).cross(p2 - p0).dot(normal) > 0.0:
		var swap := p1
		p1 = p2
		p2 = swap
	for p: Vector3 in [p0, p1, p2]:
		tool.set_normal(normal)
		tool.set_uv(Vector2(p.x + p.z, p.y))
		tool.add_vertex(p)


class Builder:
	var _surfaces := {}
	var _kit: GDScript = load(KIT_PATH)

	## Box centred at `centre`. `edge` is the bevel width in metres, 0 for sharp edges.
	func box(centre: Vector3, size: Vector3, colour: Color, edge := 0.0, basis := Basis.IDENTITY) -> Builder:
		var smallest := minf(size.x, minf(size.y, size.z))
		var bevel := minf(edge + 0.004, smallest * 0.3)
		if edge <= 0.0 or bevel < 0.003:
			var body := BoxMesh.new()
			body.size = size
			return add(body, Transform3D(basis, centre), colour)
		return add(_kit.bevel_box_mesh(size, bevel), Transform3D(basis, centre), colour)

	## Cylinder along the local Y axis of `basis`. `edge` is kept for call compatibility.
	func cylinder(centre: Vector3, radius: float, height: float, colour: Color, _edge := 0.0,
			basis := Basis.IDENTITY, sides := 14) -> Builder:
		var body := CylinderMesh.new()
		body.top_radius = radius
		body.bottom_radius = radius
		body.height = height
		body.radial_segments = sides
		body.rings = 0
		return add(body, Transform3D(basis, centre), colour)

	## Flat ring lying on the XZ plane of `basis`, for painted circles.
	func ring(centre: Vector3, radius: float, width: float, colour: Color, basis := Basis.IDENTITY) -> Builder:
		var body := TorusMesh.new()
		body.inner_radius = radius - width * 0.5
		body.outer_radius = radius + width * 0.5
		body.rings = 48
		body.ring_segments = 4
		return add(body, Transform3D(basis * Basis.from_scale(Vector3(1, 0.02 / width, 1)), centre), colour)

	## Painted stripe between two floor points.
	func stripe(from: Vector3, to: Vector3, width: float, colour: Color, thickness := 0.01) -> Builder:
		var along := to - from
		var basis := Basis(Vector3.UP, atan2(along.x, along.z))
		return box((from + to) * 0.5, Vector3(width, thickness, along.length()), colour, 0.0, basis)

	## Painted chevron pointing along `direction` on the floor.
	func chevron(tip: Vector3, direction: Vector3, arm: float, width: float, colour: Color) -> Builder:
		var heading := atan2(direction.x, direction.z)
		for side: float in [-1.0, 1.0]:
			var back := Basis(Vector3.UP, heading + side * PI * 0.25) * Vector3(0, 0, -arm)
			stripe(tip, tip + back, width, colour)
		return self

	## Filled painted arrowhead on the floor, `length` long, tip at `tip`.
	func arrow(tip: Vector3, direction: Vector3, length: float, width: float, colour: Color) -> Builder:
		var head := PrismMesh.new()
		head.size = Vector3(width, length, 0.01)
		var basis := Basis(Vector3.UP, atan2(direction.x, direction.z)) * Basis(Vector3.RIGHT, PI * 0.5)
		return add(head, Transform3D(basis, tip - direction.normalized() * length * 0.5), colour)

	func add(body: Mesh, xform: Transform3D, colour: Color) -> Builder:
		if not _surfaces.has(colour):
			_surfaces[colour] = SurfaceTool.new()
		_surfaces[colour].append_from(body, 0, xform)
		return self

	## Adds the merged mesh under `parent` and returns the holder node. `painted`
	## uses flat floor paint materials.
	func build(parent: Node3D, label: String, shadows := true, painted := false) -> Node3D:
		var holder := Node3D.new()
		holder.name = label
		var mesh := ArrayMesh.new()
		for colour: Color in _surfaces:
			_surfaces[colour].commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1,
				_kit.paint(colour) if painted else _kit.material(colour))
		var body := MeshInstance3D.new()
		body.name = "Body"
		body.mesh = mesh
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(body)
		parent.add_child(holder)
		return holder
