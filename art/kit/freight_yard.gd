extends RefCounted

const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const SHED := Vector3(30, 0, 13.0)
const SIDING := Color("7a858c")
const ASPHALT := Color("777773")
const VERGE := Color("777b56")
const GLASS := Color("526476")


static func build(parent: Node3D) -> void:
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
	art.box(SHED + Vector3(0, 2.70, -1.67), Vector3(5.1, 0.36, 0.08), Kit.INK)
	_finish_shed(art)
	for x: float in [18.4, 41.6]:
		for z: float in [-7.0, 5.0]:
			_trailer(art, Vector3(x, 0, z), Kit.IVORY_DARK if z > 0.0 else Kit.INK)
	for z: float in [-7.8, -3.9, 2.8, 6.6]:
		art.stripe(Vector3(20.25, 0.003, z), Vector3(39.75, 0.003, z), 0.026, ASPHALT)
	for x: float in [20.6, 39.4]:
		art.stripe(Vector3(x, 0.003, -10.75), Vector3(x, 0.003, 10.75), 0.23, Kit.MAST)
		for z: float in [-4, 4]:
			for bar: int in 9:
				art.stripe(Vector3(x - 0.09, 0.005, z + 0.045 * bar),
					Vector3(x + 0.09, 0.005, z + 0.045 * bar), 0.015, Kit.STEEL)
	for x: float in [27.55, 32.45]:
		art.box(Vector3(x, 1.25, -11.02), Vector3(0.23, 2.5, 0.23), Kit.INK)
	art.box(Vector3(30, 2.42, -11.02), Vector3(5.0, 0.13, 0.16), Kit.INK)
	for x: float in [28.82, 31.18]:
		for y: float in [0.15, 0.85, 1.65]:
			art.box(Vector3(x, y, -10.93), Vector3(2.34, 0.055, 0.06), Kit.INK)
		for bar: int in 11:
			art.box(Vector3(x - 1 + bar * 0.2, 0.9, -10.93), Vector3(0.025, 1.5, 0.028), Kit.INK_LIGHT)
		for end: float in [-1.16, 1.16]:
			art.box(Vector3(x + end, 0.9, -10.93), Vector3(0.047, 1.54, 0.06), Kit.INK)
	art.build(parent, "FreightYardKit")

	var shed := Kit.label("DISPATCH SHED", 0.64, Kit.IVORY, false, false, false)
	shed.position = SHED + Vector3(0, 2.71, -1.73)
	shed.rotation.y = PI
	parent.add_child(shed)
	var gate := Kit.label("GATE", 0.57, Kit.IVORY, false, false, false)
	gate.position = Vector3(30, 2.68, -10.87)
	parent.add_child(gate)


static func _trailer(art: Kit.Builder, at: Vector3, colour: Color) -> void:
	Pieces.container(art, at + Vector3.UP * 0.78, colour)
	art.box(at + Vector3.UP * 0.74, Vector3(2.38, 0.22, 6.0), Kit.MAST)
	for side: float in [-1.0, 1.0]:
		art.box(at + Vector3(side * 0.79, 0.37, -1.95), Vector3(0.12, 0.74, 0.18), Kit.MAST)
		for z: float in [1.40, 2.16]:
			art.cylinder(at + Vector3(side * 0.91, 0.39, z), 0.39, 0.27, Kit.TIRE, 0.0,
				Basis(Vector3.FORWARD, PI * 0.5))


static func _build_gate_approach(art: Kit.Builder) -> void:
	for z: float in [-15.5, -19.7, -23.9, -28.1, -32.3]:
		art.stripe(Vector3(30, -0.136, z - 0.8), Vector3(30, -0.136, z + 0.8), 0.11, Kit.IVORY_DARK)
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
		_trailer(art, at, Kit.IVORY_DARK)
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
	for x: float in [-3.37, 3.37]:
		art.box(SHED + Vector3(x, 1.99, 1.39), Vector3(2.48, 2.35, 0.14), Kit.INK)
		for slat: int in 8:
			art.box(SHED + Vector3(x, slat * 0.25 + 1.1, 1.30), Vector3(2.30, 0.065, 0.05), SIDING)
		art.box(SHED + Vector3(x, 0.48, 0.94), Vector3(2.68, 0.16, 0.9), Kit.STEEL)
		Pieces.pallet(art, SHED + Vector3(x + 0.8, 0, -0.60), Vector3(0.91, 0, 0.96), 0.14)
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
