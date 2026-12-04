extends RefCounted

const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const Props := preload("res://scripts/scenery_props.gd")
const Crossing := preload("res://scripts/crossing.gd")
const Planting := preload("res://art/kit/site_planting.gd")
const SHED := Vector3(30, 0, 13.0)
const ROAD_HALF := 1.30
const SIDING := Color("7a858c")
const ASPHALT := Color("666768")
const REPAIR := Color("727170")
const WHEEL_MARK := Color("858076")
const GALVANISED := Color("a8aaa5")
const VERGE := Color("777b56")
const GLASS := Color("526476")


static func surface(floor: StaticBody3D) -> void:
	# All three surfaces sit on the same continuous driving slab.
	var concrete := Kit.floor_material(Kit.YARD_CONCRETE, 5.0)
	concrete.set_shader_parameter("trowel", 0.008)
	concrete.set_shader_parameter("roughness", 0.92)
	var asphalt := Kit.floor_material(ASPHALT, 20.0)
	asphalt.set_shader_parameter("joint_colour", ASPHALT)
	asphalt.set_shader_parameter("mottle", 0.10)
	asphalt.set_shader_parameter("trowel", 0.0)
	asphalt.set_shader_parameter("roughness", 0.98)
	var north_edge := Crossing.CROSS_Z - ROAD_HALF
	var south_edge := Crossing.CROSS_Z + ROAD_HALF
	_surface_strip(floor, -11.0, north_edge, concrete)
	_surface_strip(floor, north_edge, south_edge, asphalt)
	_surface_strip(floor, south_edge, 11.0, concrete)


static func _surface_strip(floor: StaticBody3D, start: float, end: float, material: Material) -> void:
	var slab := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(20, end - start)
	mesh.material = material
	slab.mesh = mesh
	slab.position = Vector3(0, 0.15, (start + end) * 0.5)
	slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floor.add_child(slab)


static func build(parent: Node3D, contract_site: bool) -> void:
	var art := Kit.Builder.new()
	art.box(Vector3(30, -0.23, 0), Vector3(85, 0.08, 88), VERGE)
	art.box(Vector3(30, -0.19, 0), Vector3(39, 0.10, 30), ASPHALT)
	art.box(Vector3(30, -0.19, -24.23), Vector3(7.2, 0.10, 18.46), ASPHALT)
	art.box(Vector3(30, -0.19, -36.5), Vector3(79, 0.10, 6.1), ASPHALT)
	_build_gate_approach(art)
	_build_neighbours(art)
	art.box(SHED + Vector3(0, 1.6, 1.5), Vector3(14.5, 3.2, 0.18), SIDING)
	for side: float in [-1.0, 1.0]:
		art.box(SHED + Vector3(side * 7.25, 1.6, 0.12), Vector3(0.18, 3.2, 2.9), SIDING)
		art.box(SHED + Vector3(side * 4.8, 1.45, -1.45), Vector3(0.16, 2.9, 0.18), Kit.INK)
	var roof := Basis(Vector3.RIGHT, deg_to_rad(6.0))
	art.box(SHED + Vector3(0, 3.32, 0.15), Vector3(15.2, 0.18, 3.8), Kit.INK, 0.0, roof)
	art.box(SHED + Vector3(0, 2.70, -1.67), Vector3(5.1, 0.46, 0.08), Kit.INK)
	_finish_shed(art)
	_trailer(art, Vector3(18.2, -0.14, 3.4), Kit.IVORY_DARK)
	_trailer(art, Vector3(42.2, -0.14, -4.2), SIDING)
	for x: float in [16.7, 19.7, 40.7, 43.7]:
		art.stripe(Vector3(x, -0.134, -10.5), Vector3(x, -0.134, 10.7), 0.07, Kit.IVORY_DARK)
	_gate(art)
	_trailer_ranks(art)
	if contract_site:
		_boundary(art)
		_working_surface_marks(parent)
	Kit.wall_sign(parent, art, "JUNIPER FREIGHT", Vector3(30, 3.48, -10.86), Vector2(4.42, 0.59), 0.43)
	art.build(parent, "FreightYardKit")
	Planting.build(parent, Planting.JUNIPER)

	var shed := Kit.label("DISPATCH SHED", 0.48, Kit.IVORY, false, false, false)
	shed.position = SHED + Vector3(0, 2.70, -1.73)
	shed.rotation.y = PI
	parent.add_child(shed)
	if not contract_site:
		return
	for side: float in [-1.0, 1.0]:
		var at := Vector3(30 + 9.86 * side, 1.41, Crossing.CROSS_Z)
		var sign := Kit.label("SHUTTLE\nCROSSING", 0.14, Kit.INK_DEEP, false, true, false)
		sign.position = at - Vector3.RIGHT * side * 0.051
		sign.rotation.y = -side * PI * 0.5
		parent.add_child(sign)


static func _boundary(art: Kit.Builder) -> void:
	for x: float in [20.6, 39.4]:
		for z: float in [-4.2, 4.6]:
			art.box(Vector3(x, 0.003, z), Vector3(0.28, 0.006, 1.12), Kit.MAST)
			for bar: int in 12:
				art.stripe(Vector3(x - 0.11, 0.008, z - 0.49 + 0.089 * bar),
					Vector3(x + 0.11, 0.008, z - 0.49 + 0.089 * bar), 0.025, GALVANISED, 0.004)
	for x: float in [20.14, 39.86]:
		art.box(Vector3(x, 0.69, Crossing.CROSS_Z), Vector3(0.065, 1.38, 0.06), Kit.STEEL)
		art.box(Vector3(x, 1.41, Crossing.CROSS_Z),
			Vector3(0.065, 0.47, 0.73), Kit.ENAMEL_CREAM, Kit.LIGHT)


static func _working_surface_marks(parent: Node3D) -> void:
	var marks := Kit.Builder.new()
	for lane: float in [27.0, 30.0, 33.4]:
		for side: float in [-1.0, 1.0]:
			var x := lane + side * 0.39
			marks.stripe(Vector3(x, 0.003, -5.1), Vector3(x + side * 0.06, 0.003, -3.12),
				0.075, WHEEL_MARK, 0.003)
			marks.stripe(Vector3(x, 0.003, 3.26), Vector3(x + side * 0.14, 0.003, 5.44),
				0.07, WHEEL_MARK, 0.003)
	for side: float in [-1.0, 1.0]:
		for x: float in [21.6, 38.4]:
			var turn := signf(30.0 - x)
			var seam := Crossing.CROSS_Z + side * ROAD_HALF
			marks.stripe(Vector3(x, 0.004, seam), Vector3(x + turn * 2.24, 0.004, seam),
				0.075, REPAIR, 0.004)
			marks.stripe(Vector3(x + turn * 2.24, 0.004, seam),
				Vector3(x + turn * 2.58, 0.004, seam - side * 0.42), 0.057, REPAIR, 0.004)
	for x: float in [22.8, 37.2]:
		var z := -3.53 if x < 30.0 else 2.05
		for side: float in [-1.0, 1.0]:
			marks.stripe(Vector3(x - 0.66, 0.011, z + 0.65 * side),
				Vector3(x + 0.66, 0.011, z + 0.65 * side), 0.046, Kit.IVORY, 0.004)
		var tag := Kit.label("EMPTIES" if x < 30.0 else "DUNNAGE", 0.18, Kit.IVORY, true, true)
		tag.position = Vector3(x, 0.011, z + 0.83)
		parent.add_child(tag)
	marks.build(parent, "ApronMarks", false, true)


static func _gate(art: Kit.Builder) -> void:
	for x: float in [27.55, 32.45]:
		art.box(Vector3(x, 1.90, -11.02), Vector3(0.23, 3.80, 0.23), Kit.INK)
		art.box(Vector3(x, 0.038, -11.02), Vector3(0.40, 0.076, 0.40), GALVANISED, Kit.LIGHT)
		var hinge := x + signf(30.0 - x) * 0.12
		for y: float in [0.31, 1.44]:
			art.cylinder(Vector3(hinge, y, -10.91), 0.048, 0.21, GALVANISED, 0.0, Basis.IDENTITY, 10)
	art.box(Vector3(30, 3.48, -10.96), Vector3(4.94, 0.59, 0.17), Kit.INK, Kit.LIGHT)
	art.box(Vector3(30, 3.81, -10.96), Vector3(5.15, 0.092, 0.25), GALVANISED, Kit.LIGHT)
	for x: float in [27.88, 32.12]:
		art.box(Vector3(x, 2.96, -10.87), Vector3(0.29, 0.14, 0.28), Kit.MAST, Kit.LIGHT)
		art.box(Vector3(x, 2.878, -10.80), Vector3(0.22, 0.028, 0.12), Kit.IVORY)
	for x: float in [28.82, 31.18]:
		for y: float in [0.15, 0.85, 1.65]:
			art.box(Vector3(x, y, -10.93), Vector3(2.34, 0.055, 0.06), Kit.INK)
		for bar: int in 11:
			art.box(Vector3(x - 1 + bar * 0.2, 0.9, -10.93), Vector3(0.025, 1.5, 0.028), Kit.INK_LIGHT)
		for end: float in [-1.16, 1.16]:
			art.box(Vector3(x + end, 0.9, -10.93), Vector3(0.047, 1.54, 0.06), Kit.INK)
	art.box(Vector3(30.0, 0.90, -10.87), Vector3(0.25, 0.13, 0.055), GALVANISED, Kit.LIGHT)
	art.cylinder(Vector3(30.09, 0.46, -10.88), 0.016, 0.83, GALVANISED, 0.0, Basis.IDENTITY, 8)


static func _trailer(art: Kit.Builder, at: Vector3, colour: Color) -> void:
	const HALF_LENGTH := 6.7
	art.box(at + Vector3.UP * 2.38, Vector3(2.58, 2.57, HALF_LENGTH * 2.0), colour, Kit.HEAVY)
	art.box(at + Vector3.UP * 1.02, Vector3(2.55, 0.28, HALF_LENGTH * 2.0), Kit.MAST, Kit.MEDIUM)
	art.box(at + Vector3.UP * 3.63, Vector3(2.63, 0.14, HALF_LENGTH * 2.0), GALVANISED, Kit.MEDIUM)
	art.box(at + Vector3(0, 0.66, 0.95), Vector3(1.57, 0.38, 8.4), Kit.MAST, Kit.LIGHT)
	var axle := Basis(Vector3.FORWARD, PI * 0.5)
	for side: float in [-1.0, 1.0]:
		var leg := at + Vector3(side * 0.77, 0.54, -3.8)
		art.box(leg, Vector3(0.14, 1.08, 0.18), Kit.MAST, Kit.LIGHT)
		art.box(leg - Vector3.UP * 0.50, Vector3(0.32, 0.08, 0.36), Kit.STEEL, Kit.LIGHT)
		for z: float in [3.3, 4.45]:
			var hub := at + Vector3(side * 1.00, 0.48, z)
			art.cylinder(hub, 0.48, 0.44, Kit.TIRE, 0.0, axle, 16)
			art.cylinder(hub + Vector3.RIGHT * side * 0.22, 0.23, 0.045, GALVANISED, 0.0, axle, 12)
		for z: float in [-5.45, -3.2, -0.95, 1.3, 3.55, 5.8]:
			art.box(at + Vector3(side * 1.295, 2.38, z), Vector3(0.02, 2.5, 0.033), colour.darkened(0.14))
			art.box(at + Vector3(side * 1.285, 1.10, z), Vector3(0.03, 0.07, 0.23),
				Kit.TIP if z > 0 else Kit.IVORY)
		var door := at + Vector3(side * 0.6, 2.36, HALF_LENGTH + 0.02)
		art.box(door, Vector3(1.17, 2.42, 0.055), colour.lightened(0.08), Kit.LIGHT)
		art.cylinder(door + Vector3(-side * 0.21, 0, 0.061), 0.025, 2.17, GALVANISED)
		art.box(door + Vector3(-side * 0.16, -0.53, 0.080), Vector3(0.23, 0.055, 0.09), Kit.MAST, Kit.LIGHT)
		art.box(at + Vector3(side * 1.0, 0.99, HALF_LENGTH + 0.02), Vector3(0.21, 0.105, 0.055), Kit.TIP)
		art.box(at + Vector3(side * 0.96, 0.48, HALF_LENGTH - 0.17), Vector3(0.09, 0.69, 0.14), Kit.MAST)
		art.box(at + Vector3(side * 1.313, 2.08, 0), Vector3(0.023, 0.26, 13.23), colour.darkened(0.24))
		for z: float in [-4.9, -2.8, 0.4, 2.9, 5.15]:
			art.box(at + Vector3(side * 1.306, 1.23, z), Vector3(0.023, 0.093, 0.48), colour.darkened(0.18))
	art.box(at + Vector3(0, 0.43, HALF_LENGTH - 0.15), Vector3(2.28, 0.13, 0.14), Kit.MAST)


static func _trailer_ranks(art: Kit.Builder) -> void:
	_trailer(art, Vector3(46.0, -0.14, -1.6), Color("967c66"))
	_trailer(art, Vector3(14.5, -0.14, -7.6), Color("777f78"))
	for x: float in [13.0, 16.0, 44.5, 47.5]:
		art.stripe(Vector3(x, -0.131, -13.8), Vector3(x, -0.131, 7.6), 0.070, Kit.IVORY_DARK, 0.004)
	for side: float in [-1.0, 1.0]:
		var x := 30.0 + side * 5.7
		art.box(Vector3(x, 0.18, -14.20), Vector3(3.2, 0.26, 0.87), SIDING, Kit.LIGHT)
		art.box(Vector3(x, 0.326, -14.20), Vector3(2.76, 0.036, 0.62), VERGE)
		for y: float in [0.54, 1.04]:
			art.box(Vector3(x, y, -14.46), Vector3(3.4, 0.055, 0.055), GALVANISED)
		for end: float in [-1.0, 1.0]:
			art.box(Vector3(x + end * 1.65, 0.67, -14.46), Vector3(0.078, 1.32, 0.078), Kit.MAST)


static func transfer_stand(parent: Node3D, centre: Vector3, size: Vector3) -> void:
	var art := Kit.Builder.new()
	var half := size * 0.5
	var leg_height := size.y - 0.055
	art.box(Vector3.DOWN * 0.028, Vector3(size.x - 0.04, leg_height, size.z - 0.025), Kit.INK_DEEP, Kit.LIGHT)
	art.box(Vector3(0, half.y - 0.028, 0), Vector3(size.x, 0.055, size.z), GALVANISED, Kit.LIGHT)
	for side: float in [-1.0, 1.0]:
		var x := side * (half.x - 0.07)
		art.box(Vector3(x, half.y - 0.115, 0), Vector3(0.10, 0.16, size.z - 0.045), Kit.INK, Kit.LIGHT)
		for end: float in [-1.0, 1.0]:
			var z := end * (half.z - 0.06)
			art.box(Vector3(x, -0.029, z), Vector3(0.095, leg_height, 0.095), Kit.INK, Kit.LIGHT)
			art.box(Vector3(x, -half.y + 0.012, z), Vector3(0.14, 0.024, 0.12), Kit.STEEL)
			for bolt: float in [-0.041, 0.041]:
				art.cylinder(Vector3(x + bolt, -half.y + 0.028, z), 0.011, 0.012, GALVANISED,
					0.0, Basis.IDENTITY, 6)
		art.box(Vector3(x, -half.y + 0.17, 0), Vector3(0.063, 0.076, size.z - 0.12), Kit.INK_LIGHT)
	for end: float in [-1.0, 1.0]:
		art.box(Vector3(0, half.y - 0.14, end * (half.z - 0.055)),
			Vector3(size.x - 0.13, 0.12, 0.09), Kit.INK, Kit.LIGHT)
		for x: float in [-0.39, 0.39]:
			art.box(Vector3(x, half.y - 0.135, end * (half.z - 0.007)),
				Vector3(0.16, 0.045, 0.01), Kit.ENAMEL)
	art.build(parent, "TransferStandArt").position = centre


static func stock_equipment(parent: Node3D) -> void:
	for x: float in [37.04, 37.36]:
		var chock := Props.body("WheelChock", Vector3(x, 0.002, 2.02), 7.0, 0.72)
		var art := Kit.Builder.new()
		var foot := Vector3(0, 0.032, 0)
		var foot_size := Vector3(0.185, 0.064, 0.25)
		Props.box(chock, foot_size, foot)
		art.box(foot, foot_size, Kit.TIRE, Kit.LIGHT)
		var slope := Basis(Vector3.RIGHT, deg_to_rad(30.0))
		var wedge := Vector3(0, 0.075, 0.021)
		var wedge_size := Vector3(0.175, 0.060, 0.21)
		Props.box(chock, wedge_size, wedge).basis = slope
		art.box(wedge, wedge_size, Kit.TIRE, Kit.LIGHT, slope)
		art.box(Vector3(0, 0.068, 0.129), Vector3(0.13, 0.027, 0.012), Kit.ENAMEL)
		art.build(chock, "ChockArt")
		Props.place(parent, chock)


static func _build_gate_approach(art: Kit.Builder) -> void:
	for z: float in [-15.5, -19.7, -23.9, -28.1, -32.3]:
		art.stripe(Vector3(30, -0.136, z - 0.8), Vector3(30, -0.136, z + 0.8), 0.11, Kit.IVORY_DARK)
	for patch: Vector3 in [Vector3(27.86, -0.138, -16.2), Vector3(32.88, -0.138, -25.4),
			Vector3(33.12, -0.138, -31.2)]:
		art.box(patch, Vector3(0.72, 0.004, 1.90), REPAIR, 0.0, Basis(Vector3.UP, 0.07))
	for x: float in [26.4, 33.6]:
		art.stripe(Vector3(x, -0.132, -33.1), Vector3(x, -0.132, -11), 0.14, Kit.IVORY_DARK)
		art.box(Vector3(x, -0.025, -15.5), Vector3(0.35, 0.2, 7.5), SIDING)
	art.stripe(Vector3(27, -0.129, -12.2), Vector3(32.7, -0.129, -12.2), 0.20, Kit.IVORY)
	var booth := Vector3(35.5, 0, -15.25)
	art.box(booth + Vector3.UP * 1.2, Vector3(2.4, 2.4, 2.3), Kit.WALL, Kit.LIGHT)
	art.box(booth + Vector3.UP * 2.47, Vector3(2.65, 0.18, 2.55), Kit.INK, Kit.LIGHT)
	_glazing(art, booth + Vector3(-1.21, 1.52, 0), Basis(Vector3.UP, -PI * 0.5), 1.65, 0.88)
	_glazing(art, booth + Vector3(0, 1.52, 1.16), Basis.IDENTITY, 1.70, 0.88)
	Pieces.bollard(art, booth + Vector3(-1.38, 0, 1.55))
	for x: float in [24.5, 35.0]:
		_lamp(art, Vector3(x, 0, -16.8), signf(30.0 - x))


static func _build_neighbours(art: Kit.Builder) -> void:
	_hall(art, Vector3(14, 0, -26), 15.0, Kit.WALL)
	_hall(art, Vector3(47, 0, -25), 16.0, SIDING)
	_hall(art, Vector3(51.5, 0, 11), 14.0, Kit.WALL)
	for at: Vector3 in [Vector3(20, 0, -17.8), Vector3(42.8, 0, -17.5), Vector3(46.3, 0, -17.5)]:
		Pieces.container(art, at - Vector3.UP * 0.14, Kit.IVORY_DARK)
	Pieces.container(art, Vector3(14.5, 0, 7.4), Color("9a6956"), PI * 0.5)
	Pieces.container(art, Vector3(14.5, 2.6, 7.4), Kit.INK_LIGHT, PI * 0.5)
	_lamp(art, Vector3(44.7, 0, 1.6), -1.0)
	_lamp(art, Vector3(21.2, 0, 12.2), 1.0)


static func _hall(art: Kit.Builder, at: Vector3, width: float, siding: Color) -> void:
	art.box(at + Vector3.UP * 2.6, Vector3(width, 5.2, 9), siding)
	art.box(at + Vector3.UP * 5.3, Vector3(width + 0.28, 0.2, 9.25), Kit.INK)
	art.box(at + Vector3(0, 0.40, 4.53), Vector3(width, 0.8, 0.12), SIDING)
	for x: float in [-0.30, -0.10, 0.10, 0.30]:
		_glazing(art, at + Vector3(x * width, 4.1, 4.53), Basis.IDENTITY, 1.9, 0.56)
	for x: float in [-0.24, 0.24]:
		var door := at + Vector3(x * width, 1.7, 4.55)
		art.box(door, Vector3(2.45, 3.1, 0.10), Kit.MAST, Kit.LIGHT)
		for slat: int in 10:
			art.box(door + Vector3(0, slat * 0.28 - 1.24, 0.065), Vector3(2.26, 0.045, 0.04), Kit.INK_LIGHT)
		art.box(door + Vector3(0, -1.38, 0.42), Vector3(2.55, 0.26, 0.72), Kit.IVORY_DARK)


static func _finish_shed(art: Kit.Builder) -> void:
	art.box(SHED + Vector3(-6.18, 1.4, -1.39), Vector3(1.95, 2.8, 0.12), SIDING)
	art.box(SHED + Vector3(-6.15, 1.01, -1.47), Vector3(1.01, 2.02, 0.08), Kit.INK, Kit.LIGHT)
	art.box(SHED + Vector3(6.18, 1.4, -1.39), Vector3(1.95, 2.8, 0.12), SIDING)
	_glazing(art, SHED + Vector3(6.18, 1.64, -1.48), Basis(Vector3.UP, PI), 1.42, 1.0)
	art.box(SHED + Vector3(0, 3.07, -1.60), Vector3(15.08, 0.14, 0.12), GALVANISED, Kit.LIGHT)
	for x: float in [-7.0, 7.0]:
		art.cylinder(SHED + Vector3(x, 1.59, -1.59), 0.039, 3.02, GALVANISED, 0.0, Basis.IDENTITY, 10)
		art.box(SHED + Vector3(x, 0.13, -1.64), Vector3(0.093, 0.093, 0.22), GALVANISED, Kit.LIGHT)
	for x: float in [-4.8, 4.8]:
		art.box(SHED + Vector3(x, 0.062, -1.45), Vector3(0.29, 0.124, 0.29), Kit.STEEL, Kit.LIGHT)
	for x: float in [-3.37, 3.37]:
		art.box(SHED + Vector3(x, 1.99, 1.39), Vector3(2.48, 2.35, 0.14), Kit.INK)
		for slat: int in 8:
			art.box(SHED + Vector3(x, slat * 0.25 + 1.1, 1.30), Vector3(2.30, 0.065, 0.05), SIDING)
		art.box(SHED + Vector3(x, 0.48, 0.94), Vector3(2.68, 0.16, 0.9), Kit.STEEL)
		Pieces.pallet(art, SHED + Vector3(x + 0.8, 0, -0.60), Vector3(0.91, 0, 0.96), 0.14)
		art.box(SHED + Vector3(x, 2.90, -0.63), Vector3(0.68, 0.12, 0.19), Kit.MAST, Kit.LIGHT)
		art.box(SHED + Vector3(x, 2.83, -0.63), Vector3(0.60, 0.03, 0.15), Kit.IVORY)
	art.box(SHED + Vector3(-1.35, 1.1, 0.48), Vector3(1.12, 2.2, 0.65), Kit.INK_LIGHT)
	for hook: int in 4:
		art.box(SHED + Vector3(-1.71 + hook * 0.24, 1.43, 0.13), Vector3(0.08, 0.56, 0.025), Kit.STEEL)


static func _glazing(art: Kit.Builder, at: Vector3, facing: Basis, width: float, height: float) -> void:
	art.box(at, Vector3(width, height, 0.055), Kit.MAST, Kit.LIGHT, facing)
	for side: float in [-1.0, 1.0]:
		var offset := facing * Vector3(side * width * 0.25, 0, 0.041)
		art.box(at + offset, Vector3(width * 0.5 - 0.11, height - 0.11, 0.022), GLASS, 0.0, facing)


static func _lamp(art: Kit.Builder, base: Vector3, direction: float) -> void:
	art.cylinder(base + Vector3.UP * 2.7, 0.076, 5.4, Kit.MAST)
	art.box(base + Vector3(direction * 0.41, 5.32, 0), Vector3(0.85, 0.09, 0.08), Kit.MAST)
	art.box(base + Vector3(direction * 0.85, 5.29, 0), Vector3(0.34, 0.11, 0.25), SIDING)
	art.box(base + Vector3(direction * 0.85, 5.23, 0), Vector3(0.26, 0.02, 0.19), Kit.IVORY)
