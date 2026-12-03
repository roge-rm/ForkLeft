extends RefCounted

const Kit := preload("res://art/kit/service_kit.gd")
const Pallet := preload("res://scripts/pallet.gd")
const Venues := preload("res://scripts/venue_catalogue.gd")

const SHED_PANEL := Color("91a3a0")
const SHED_STEEL := Color("34474a")
const TRACK_BALLAST := Color("716d61")
const TRACK_TIE := Color("5a5045")
const RAIL := Color("737d7d")
const STOCK := [Color("965b49"), Color("547c81"), Color("9b8a65"), Color("73806d")]
const TRACK_X := 32.0

static func build(site: Node3D, art: Kit.Builder, paint: Kit.Builder) -> void:
	_landscape(art)
	_rail_shed(site, art)
	_siding(art)
	_stack_rows(art)
	_lights(site, art)
	_apron_wear(paint)


static func _rail_shed(site: Node3D, art: Kit.Builder) -> void:
	var footprint := Venues.PORT_RAIL_SHED
	var centre := footprint.get_center()
	var front := footprint.position.x
	var back := footprint.end.x
	const EAVES := 4.80
	const RIDGE := 6.10
	# The existing shed wall is the collision face. The doors project towards the apron.
	for z: float in [-5.0, 0.5, 6.0]:
		art.box(Vector3(front - 0.054, 1.75, z), Vector3(0.105, 3.5, 3.85), SHED_STEEL, Kit.LIGHT)
		for slat: int in 17:
			art.box(Vector3(front - 0.116, 0.22 + slat * 0.188, z), Vector3(0.026, 0.122, 3.59),
				SHED_PANEL.darkened(0.22), 0.005)
		for edge: float in [-1.0, 1.0]:
			art.box(Vector3(front - 0.097, 1.86, z + edge * 1.95), Vector3(0.18, 3.72, 0.105), SHED_STEEL)
		art.box(Vector3(front - 0.137, 3.60, z), Vector3(0.26, 0.16, 4.00), SHED_STEEL, Kit.LIGHT)
		art.box(Vector3(front - 0.081, 3.73, z), Vector3(0.16, 0.07, 0.34), Kit.IVORY)
	for z: float in [-7.67, -2.25, 3.25, 8.74]:
		art.box(Vector3(front - 0.026, 2.35, z), Vector3(0.074, 4.7, 0.13), SHED_STEEL)
	for x: float in [front, back]:
		art.box(Vector3(x, EAVES - 0.115, centre.y), Vector3(0.27, 0.23, footprint.size.y + 0.35), SHED_STEEL)
	var ridge_x := front + 3.24
	for x: float in [front, back]:
		var span := ridge_x - x
		var angle := atan2(RIDGE - EAVES, span)
		if span < 0.0:
			angle -= PI
		var slope := Basis(Vector3.BACK, angle)
		var roof := Vector3((x + ridge_x) * 0.5, (EAVES + RIDGE) * 0.5, centre.y)
		var width := Vector2(span, RIDGE - EAVES).length()
		art.box(roof, Vector3(width + 0.12, 0.17, footprint.size.y + 0.57), SHED_STEEL, 0.012, slope)
		for seam: int in 12:
			var at := roof + slope.y * 0.093 + Vector3.BACK * (-8.72 + seam * 1.58)
			art.box(at, Vector3(width, 0.048, 0.065), SHED_STEEL.lightened(0.22), 0.0, slope)
		for end: float in [footprint.position.y, footprint.end.y]:
			var gable := PrismMesh.new()
			gable.size = Vector3(absf(span), RIDGE - EAVES, 0.09)
			gable.left_to_right = 1.0 if span > 0.0 else 0.0
			art.add(gable, Transform3D(Basis.IDENTITY, Vector3(roof.x, roof.y - 0.02, end)), SHED_PANEL)
	art.box(Vector3(ridge_x, RIDGE + 0.018, centre.y), Vector3(0.30, 0.21, footprint.size.y + 0.62), SHED_STEEL.lightened(0.19))
	Kit.wall_sign(site, art, "PORT MASON  /  RAIL TRANSFER", Vector3(front - 0.044, 4.29, 0.5),
		Vector2(7.20, 0.51), 0.34, -PI * 0.5)


static func _siding(art: Kit.Builder) -> void:
	art.box(Vector3(TRACK_X, -0.139, -1), Vector3(4.38, 0.20, 98.0), TRACK_BALLAST, 0.08)
	for index: int in 129:
		var at := Vector3(TRACK_X, -0.018, -47.5 + index * 0.73)
		art.box(at, Vector3(2.32, 0.12, 0.215), TRACK_TIE.darkened(0.045 * (index % 3)), 0.012)
		for side: float in [-1.0, 1.0]:
			art.box(at + Vector3(side * 0.718, 0.064, 0), Vector3(0.225, 0.026, 0.19), Kit.MAST)
	for side: float in [-1.0, 1.0]:
		var rail_x := TRACK_X + side * 0.718
		art.box(Vector3(rail_x, 0.098, -1.00), Vector3(0.053, 0.115, 97.6), RAIL.darkened(0.23))
		art.box(Vector3(rail_x, 0.151, -1.00), Vector3(0.078, 0.025, 97.6), RAIL.lightened(0.22))
	_well_car(art, Vector3(TRACK_X, 0, -23.8), STOCK[1], true)
	_well_car(art, Vector3(TRACK_X, 0, -10.85), STOCK[0], false)
	_well_car(art, Vector3(TRACK_X, 0, 23.3), STOCK[2], true)


static func _well_car(art: Kit.Builder, at: Vector3, colour: Color, loaded: bool) -> void:
	const CAR := Color("664b3e")
	var axis := Basis(Vector3.FORWARD, PI * 0.5)
	art.box(at + Vector3.UP * 0.94, Vector3(2.78, 0.25, 12.35), CAR, Kit.MEDIUM)
	for side: float in [-1.0, 1.0]:
		art.box(at + Vector3(1.40 * side, 0.83, 0), Vector3(0.13, 0.46, 12.52), CAR.darkened(0.16))
		art.box(at + Vector3(0, 0.49, side * 6.35), Vector3(0.23, 0.20, 0.54), Kit.MAST, Kit.LIGHT)
		for offset: float in [4.24, 5.12]:
			var z := side * offset
			art.cylinder(at + Vector3(0, 0.51, z), 0.078, 1.83, Kit.MAST, 0.0, axis, 10)
			for x: float in [-0.76, 0.76]:
				art.cylinder(at + Vector3(x, 0.51, z), 0.356, 0.16, Kit.MAST, 0.0, axis, 18)
			art.box(at + Vector3(1.10 * side, 0.92, z), Vector3(0.052, 0.079, 0.28), Kit.ENAMEL)
	if loaded:
		_distant_container(art, at + Vector3(0, 1.065, -2.82), colour, true)


static func _stack_rows(art: Kit.Builder) -> void:
	# The working apron stops at z +/-38. The background stacks are outside it.
	for group: int in 3:
		var first_x := -26.0 + group * 18.9
		for slot: int in 2:
			var x := first_x + slot * 6.27
			var tiers := [2, 3, 2, 1, 3, 2][group * 2 + slot] as int
			for tier: int in tiers:
				var paint: Color = STOCK[(group + slot + tier * 2) % STOCK.size()]
				_distant_container(art, Vector3(x, -0.20 + Pallet.CONTAINER_SIZE.y * tier, -41.9), paint)
	for group: int in 2:
		for slot: int in 2:
			var x := -20.1 + group * 29.6 + slot * 6.27
			var tiers := 1 + (group + slot) % 3
			for tier: int in tiers:
				var paint: Color = STOCK[(group * 2 + slot + tier) % STOCK.size()]
				_distant_container(art, Vector3(x, -0.20 + Pallet.CONTAINER_SIZE.y * tier, 42.5), paint)


static func _distant_container(art: Kit.Builder, at: Vector3, colour: Color, along_z := false) -> void:
	var size := Pallet.CONTAINER_SIZE
	var facing := Basis(Vector3.UP, PI * 0.5) if along_z else Basis.IDENTITY
	art.box(at + Vector3.UP * size.y * 0.5, size - Vector3(0.06, 0.065, 0.07), colour, 0.024, facing)
	var surround := colour.darkened(0.21)
	for y: float in [0.047, size.y - 0.047]:
		art.box(at + Vector3.UP * y, Vector3(size.x, 0.09, size.z), surround, 0.010, facing)
	for x: float in [-2.92, 2.92]:
		for z: float in [-1.14, 1.14]:
			art.box(at + facing * Vector3(x, size.y * 0.5, z), Vector3(0.20, size.y, 0.15), surround, 0.0, facing)
	for z: float in [-1.199, 1.199]:
		for rib: int in 14:
			art.box(at + facing * Vector3(-2.78 + 0.425 * rib, size.y * 0.5, z),
				Vector3(0.045, 2.38, 0.035), colour.lightened(0.12), 0.0, facing)
	var end := facing * Vector3(2.999, 1.35, -0.58)
	art.box(at + end, Vector3(0.025, 0.68, 0.12), colour.lightened(0.15), 0.0, facing)


static func _landscape(art: Kit.Builder) -> void:
	art.box(Vector3(27.0, -0.34, 0), Vector3(136.0, 0.26, 170.0), Color("777b73"))
	art.box(Vector3(36.0, -0.145, -58.0), Vector3(85.0, 0.091, 13.0), Color("696e69"))
	art.box(Vector3(38.0, -0.148, 55.0), Vector3(82.0, 0.095, 9.5), Color("6b716b"))
	for z: float in [-39.0, 39.0]:
		for y: float in [0.36, 1.81]:
			art.box(Vector3(0, y, z), Vector3(61, 0.043, 0.053), SHED_STEEL)
		for post: int in 21:
			art.box(Vector3(-30 + post * 3, 0.93, z), Vector3(0.085, 1.90, 0.078), SHED_STEEL)
	for z: float in [-57.0, -38.0, 38.0, 58.0]:
		var h := 5.5 if z < 0.0 else 4.1
		for offset: float in [0, 11.5]:
			var at := Vector3(49.0 + offset, 0, z + offset * 0.16)
			art.box(at + Vector3.UP * h * 0.5, Vector3(10.1, h, 14.35), Color("798788"))
			art.box(at + Vector3.UP * h, Vector3(10.8, 0.23, 14.9), SHED_STEEL)
			art.box(at + Vector3(-5.052, h - 0.76, 0), Vector3(0.046, 0.38, 12.9), Color("5b6d73"))
	for x: float in [-24.0, -6.0, 15.0]:
		art.box(Vector3(x - 5.7, 4.42, -51.2), Vector3(0.49, 9.5, 0.52), SHED_STEEL)
		art.box(Vector3(x + 5.7, 4.42, -51.2), Vector3(0.49, 9.5, 0.52), SHED_STEEL)
		art.box(Vector3(x, 9.11, -51.2), Vector3(12.85, 0.57, 0.74), SHED_STEEL)
		art.box(Vector3(x + 1.22, 8.64, -51.2), Vector3(0.72, 0.44, 0.80), SHED_STEEL)
		art.box(Vector3(x + 1.22, 7.25, -51.2), Vector3(0.044, 2.56, 0.062), SHED_STEEL)
	_west_boundary(art)


static func _west_boundary(art: Kit.Builder) -> void:
	art.box(Vector3(-63.0, -0.35, 0), Vector3(44.8, 0.26, 170.0), Color("75796f"))
	art.box(Vector3(-33.55, -0.17, 0), Vector3(5.12, 0.09, 85.0), Color("696c64"))
	for y: float in [0.36, 1.81]:
		art.box(Vector3(-30.52, y, 0), Vector3(0.053, 0.043, 78.0), SHED_STEEL)
	for post: int in 27:
		art.box(Vector3(-30.52, 0.84, -39 + post * 3), Vector3(0.085, 2.08, 0.078), SHED_STEEL)

	_west_store(art, Vector3(-43.5, -0.22, -26.4), 19.8, 4.22)
	_west_store(art, Vector3(-47.7, -0.22, -3.5), 21.7, 5.35)
	_west_store(art, Vector3(-44.5, -0.22, 28.4), 24.5, 4.08)
	for z: float in [9.4, 13.4]:
		var vessel := Vector3(-53.3, 3.62, z)
		art.cylinder(vessel, 1.52, 7.63, Color("828782"), 0.0, Basis.IDENTITY, 18)
		art.cylinder(vessel + Vector3.UP * 3.79, 1.55, 0.12, Color("6c7876"), 0.0, Basis.IDENTITY, 18)
		art.cylinder(vessel + Vector3.UP * 4.10, 0.13, 0.57, SHED_STEEL, 0.0, Basis.IDENTITY, 8)
	for z: float in [-39.0, -34.7, -18.3, -15.2, -8.5, 6.2, 9.0, 17.8, 27.3, 35.8, 39.1]:
		var shrub := SphereMesh.new()
		shrub.radial_segments = 9
		shrub.rings = 5
		shrub.radius = 1.0
		shrub.height = 2.0
		var at := Vector3(-37.0 - cos(z) * 1.2, 0.68, z)
		var shape := Basis.from_scale(Vector3(1.02, 0.82 + sin(z) * 0.15, 1.6))
		art.add(shrub, Transform3D(shape, at), Color("596b5e"))


static func _west_store(art: Kit.Builder, at: Vector3, length: float, height: float) -> void:
	const WIDTH := 11.4
	const RISE := 1.30
	var siding := Color("7d8987")
	var roof := SHED_STEEL.lightened(0.16)
	art.box(at + Vector3.UP * height * 0.5, Vector3(WIDTH, height, length), siding)
	var gable := PrismMesh.new()
	gable.size = Vector3(WIDTH, RISE, length)
	art.add(gable, Transform3D(Basis.IDENTITY, at + Vector3.UP * (height + RISE * 0.5)), siding)
	for side: float in [-1.0, 1.0]:
		var flat := WIDTH * 0.5
		var slope := Basis(Vector3.BACK, -side * atan2(RISE, flat))
		var sheet := at + Vector3(flat * side * 0.5, height + RISE * 0.5, 0)
		art.box(sheet, Vector3(Vector2(flat, RISE).length() + 0.16, 0.16, length + 0.46), roof, 0.0, slope)
	art.box(at + Vector3(WIDTH * 0.5 + 0.045, height - 0.52, 0),
		Vector3(0.10, 0.36, length * 0.75), Color("586a6b"))
	for bay: float in [-0.30, -0.10, 0.10, 0.30]:
		art.box(at + Vector3(WIDTH * 0.5 + 0.05, 1.25, bay * length),
			Vector3(0.11, 2.50, length * 0.13), siding.darkened(0.22), 0.012)


static func _lights(site: Node3D, art: Kit.Builder) -> void:
	for x: float in [-46.0, 46.0]:
		var offsets := [-18.0, -7.2, 19.0] if x > 0.0 else [-38.0, -15.35, 12.0]
		for z: float in offsets:
			var at := Vector3(x, -0.21, z)
			var arm := -signf(x) * 0.49
			art.cylinder(at + Vector3.UP * 0.24, 0.26, 0.48, Kit.CONCRETE, 0.0, Basis.IDENTITY, 12)
			art.cylinder(at + Vector3.UP * 4.79, 0.088, 9.26, SHED_STEEL)
			art.box(at + Vector3(arm, 9.35, 0), Vector3(1.38, 0.12, 0.13), SHED_STEEL)
			var lamp := at + Vector3(arm * 1.88, 9.35, 0)
			art.box(lamp, Vector3(0.63, 0.155, 0.80), Kit.MAST, Kit.LIGHT)
			art.box(lamp - Vector3.UP * 0.083, Vector3(0.46, 0.026, 0.65), Kit.IVORY)
			var fixture := SpotLight3D.new()
			fixture.position = lamp - Vector3.UP * 0.060
			fixture.rotation.x = -PI * 0.5
			fixture.light_color = Color("fff0d5")
			fixture.light_energy = 0.37
			fixture.spot_range = 15.8
			fixture.spot_angle = 47.0
			site.add_child(fixture)


static func _apron_wear(paint: Kit.Builder) -> void:
	var tread := Color("676a62")
	for lane: float in [-20.0, -10.5, -1.0, 8.5, 18.0]:
		for side: float in [-1.0, 1.0]:
			for run: int in 8:
				var z := 13.0 + run * 1.44
				var edge := lane + side * (1.61 + sin(z * 0.51 + lane) * 0.085)
				paint.stripe(Vector3(edge, 0.002, z), Vector3(edge + side * 0.039, 0.002, z + 1.02),
					0.11 + (run % 3) * 0.023, tread.lightened((run % 4) * 0.038), 0.0015)
	for lane: float in [-21.0, -11.5, -2.0, 7.5, 17.0]:
		for side: float in [-1.0, 1.0]:
			for run: int in 7:
				var z := -28.0 + run * 1.44
				var edge := lane + side * (1.61 + sin(z * 0.46 + lane) * 0.078)
				paint.stripe(Vector3(edge, 0.002, z), Vector3(edge - side * 0.025, 0.002, z + 0.98),
					0.10 + (run % 3) * 0.022, tread.lightened((run % 4) * 0.038), 0.0015)
	for i: int in 8:
		var z := -12.75 + i * 2.55
		paint.stripe(Vector3(22.01, 0.006, z), Vector3(22.01, 0.006, z + 1.73), 0.075, Color("c3a356"), 0.003)
