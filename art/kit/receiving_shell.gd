extends RefCounted

const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const Props := preload("res://scripts/scenery_props.gd")
const JackArt := preload("res://art/models/pallet_jack.glb")
const Planting := preload("res://art/kit/site_planting.gd")

const EAVES := 6.2
const RIDGE := 7.25
const DOCK := Vector3(-4.0, 0.0, 11.0)
const DOCK_WIDTH := 2.6
const DOCK_HEIGHT := 3.7
const RECEIVING_END := -15.0
const COURT_END := 22.0
const ROAD_Y := -0.56
const RAMP_X := 4.2
const RAMP_END := 14.1
const TRAILER_END := 18.9
const PANEL_SEAM := Color("b7b2a8")


static func build(world: Node3D) -> void:
	var walls := Kit.Builder.new()
	_wall(world, walls, "NorthWall", Vector3(0, EAVES * 0.5, RECEIVING_END), Vector3(20, EAVES, 0.3))
	for side: float in [-1.0, 1.0]:
		var label := "WestWall" if side < 0.0 else "EastWall"
		_wall(world, walls, label, Vector3(side * 10, EAVES * 0.5, -2), Vector3(0.3, EAVES, 26))
		for z: float in [-13.0, -9.0, -5.0, -1.0, 3.0, 7.0, 10.7]:
			Pieces.column(walls, Vector3(side * 9.79, 0, z), EAVES)

	var edge := -10.0
	for x: float in [DOCK.x, RAMP_X, 10.0 + DOCK_WIDTH * 0.5]:
		var jamb := x - DOCK_WIDTH * 0.5
		_wall(world, walls, "SouthWall", Vector3((edge + jamb) * 0.5, EAVES * 0.5, DOCK.z),
			Vector3(jamb - edge, EAVES, 0.3))
		if jamb < 10.0:
			_wall(world, walls, "DockHeader", Vector3(x, (EAVES + DOCK_HEIGHT) * 0.5, DOCK.z),
				Vector3(DOCK_WIDTH, EAVES - DOCK_HEIGHT, 0.3))
		edge = x + DOCK_WIDTH * 0.5
	for x: float in [-8.0, -2.0, 2.0, 6.0]:
		for z: float in [RECEIVING_END + 0.21, DOCK.z - 0.21]:
			Pieces.column(walls, Vector3(x, 0, z), EAVES)
	walls.build(world, "ShellArt", false)

	_roof(world)
	_loading_court(world)
	Pieces.dock_door(world, "InboundDoor", Vector3(0, 0, RECEIVING_END + 0.16), Vector3.BACK, "D1")
	Pieces.dock_door(world, "DockSouthWest", DOCK + Vector3.FORWARD * 0.16, Vector3.FORWARD, "D2", true, DOCK_HEIGHT)
	Pieces.dock_door(world, "GradeDoor", Vector3(RAMP_X, 0, DOCK.z - 0.16), Vector3.FORWARD, "D3", true, DOCK_HEIGHT)
	build_packing_area(world, world)
	var service := Kit.Builder.new()
	service.box(Vector3(9.83, 1.05, -7.8), Vector3(0.06, 2.1, 0.98), Kit.INK, Kit.LIGHT)
	service.box(Vector3(9.79, 1.04, -7.56), Vector3(0.04, 0.06, 0.29), Kit.STEEL)
	service.build(world, "ServiceDoor", false)
	var exit_sign := Kit.label("EXIT", 0.19, Kit.IVORY, false, true, false)
	exit_sign.position = Vector3(9.78, 2.28, -7.8)
	exit_sign.rotation.y = -PI * 0.5
	world.add_child(exit_sign)
	_workstations(world)


static func _workstations(world: Node3D) -> void:
	var art := Kit.Builder.new()
	for z: float in [-8.0, -4.0, 0.0, 4.0, 8.0]:
		for side: float in [-1.0, 1.0]:
			art.box(Vector3(side * 9.79, 3.63, z), Vector3(0.10, 0.19, 0.07), Kit.INK)
	for side: float in [-1.0, 1.0]:
		art.box(Vector3(side * 9.79, 3.63, 0), Vector3(0.066, 0.066, 20.9), Kit.HOSE)
	for centre: Vector3 in [Vector3(-9.77, 2.08, 0.4), Vector3(9.77, 2.08, 1.9)]:
		var facing := Basis(Vector3.UP, -signf(centre.x) * PI * 0.5)
		art.box(centre, Vector3(2.24, 0.99, 0.075), Kit.INK, Kit.LIGHT, facing)
		for x: float in [-0.72, 0.0, 0.72]:
			var pane := centre + facing * Vector3(x, 0, 0.057)
			art.box(pane, Vector3(0.65, 0.83, 0.052), Color("596b76"), Kit.LIGHT, facing)
			art.box(pane + facing * Vector3(-0.20, 0, 0.029), Vector3(0.045, 0.75, 0.012), Kit.INK_LIGHT, 0.0, facing)
	art.box(Vector3(0, 4.12, RECEIVING_END + 0.19), Vector3(19.55, 0.075, 0.11), Kit.INK_LIGHT)
	for x: float in [-6.05, 1.92, 7.31]:
		art.box(Vector3(x, 2.75, RECEIVING_END + 0.20), Vector3(0.075, 2.72, 0.09), Kit.INK_LIGHT)
		art.box(Vector3(x, 1.42, RECEIVING_END + 0.27), Vector3(0.27, 0.40, 0.16), Kit.MAST, Kit.LIGHT)
		art.box(Vector3(x, 1.46, RECEIVING_END + 0.363), Vector3(0.105, 0.095, 0.024), Kit.ENAMEL)
	for x: float in [-6.34, -2.20, 2.35]:
		var control := Vector3(x, 1.28, 10.77)
		art.box(control, Vector3(0.26, 0.35, 0.12), Kit.MAST, Kit.LIGHT)
		art.box(control + Vector3(0, 0.065, -0.067), Vector3(0.085, 0.085, 0.024), Kit.ENAMEL)
		art.box(control + Vector3(0, -0.067, -0.067), Vector3(0.065, 0.065, 0.024), Kit.IVORY)
	for point: Vector3 in [Vector3(-9.73, 0.96, -0.83), Vector3(9.73, 0.96, 8.12)]:
		art.cylinder(point, 0.10, 0.37, Kit.HOSE)
		art.cylinder(point + Vector3.UP * 0.21, 0.056, 0.068, Kit.STEEL)
		art.box(point + Vector3(0, 0.25, 0.04), Vector3(0.11, 0.034, 0.18), Kit.INK)
	var dock_wall := DOCK.z - 0.15
	var dock_sign := "DOCK D2  >" if OS.has_feature("web") else "DOCK D2  →"
	Kit.wall_sign(world, art, dock_sign, Vector3(0, 2.30, dock_wall),
		Vector2(3.5, 0.65), 0.46, PI)
	Kit.wall_sign(world, art, "VEHICLE ACCESS", Vector3(RAMP_X, 4.68, dock_wall),
		Vector2(DOCK_WIDTH - 0.24, 0.56), 0.36, PI)
	art.build(world, "Workstations", false)
	var sign_at := Vector3(0, 4.80, RECEIVING_END + 0.18)
	var board := Kit.Builder.new()
	board.box(sign_at, Vector3(3.54, 0.92, 0.06), Kit.INK, Kit.LIGHT)
	var receiving_sign := board.build(world, "ReceivingSign", false)
	var company := Kit.label("CEDAR WHOLESALE", 0.34, Kit.IVORY, false, false, false)
	company.position = sign_at + Vector3(0, 0.15, 0.036)
	receiving_sign.add_child(company)
	var receiving := Kit.label("RECEIVING", 0.22, Kit.IVORY, false, false, false)
	receiving.position = sign_at + Vector3(0, -0.20, 0.036)
	receiving_sign.add_child(receiving)


static func _wall(world: Node3D, art: Kit.Builder, label: String, at: Vector3, size: Vector3) -> void:
	world.solid(world, label, at, size)
	Pieces.wall(art, at, size)
	if size.x < 0.4:
		var x := at.x - signf(at.x) * size.x * 0.5
		for z: int in range(-14, 11):
			art.box(Vector3(x, 3.85, z), Vector3(0.023, 3.9, 0.034), PANEL_SEAM)
		return
	var z := at.z - signf(at.z) * size.z * 0.5
	var count := floori(size.x / 1.65)
	for panel: int in range(1, count):
		var x := at.x + size.x * (float(panel) / count - 0.5)
		art.box(Vector3(x, 3.85, z), Vector3(0.027, 2.75, 0.012), PANEL_SEAM)


static func _roof(world: Node3D) -> void:
	var roof := Kit.Builder.new()
	var slope := atan2(RIDGE - EAVES, 10.0)
	for side: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.BACK, -side * slope)
		var span := Vector3(Vector2(10, RIDGE - EAVES).length(), 0.16, 26.4)
		var centre := Vector3(side * 5, (RIDGE + EAVES) * 0.5, -2)
		roof.box(centre, span, Kit.WALL, 0.0, turn)
		var collider: StaticBody3D = world.solid(world, "RoofWest" if side < 0 else "RoofEast", centre, span)
		collider.basis = turn
		for index: int in range(1, 5):
			var x := side * index * 2.0
			roof.box(Vector3(x, RIDGE - absf(x) * (RIDGE - EAVES) / 10.0 - 0.17, -2),
				Vector3(0.12, 0.18, 26), Kit.STEEL)
	for z: float in [RECEIVING_END, -10.6, -6.2, -1.8, 2.6, 7.0, DOCK.z]:
		roof.box(Vector3(0, EAVES - 0.18, z), Vector3(19.85, 0.16, 0.14), Kit.INK)
		for side: float in [-1.0, 1.0]:
			_beam(roof, Vector3(side * 9.75, EAVES - 0.18, z), Vector3(0, RIDGE - 0.13, z), 0.13)
			_beam(roof, Vector3(side * 5.5, EAVES - 0.18, z), Vector3(side * 3.0, RIDGE - 0.5, z), 0.11)
		_beam(roof, Vector3(0, EAVES - 0.18, z), Vector3(0, RIDGE - 0.13, z), 0.11)
	roof.build(world, "RoofArt", false)
	# Seal the gable ends between the wall and roof.
	var gables := SurfaceTool.new()
	gables.begin(Mesh.PRIMITIVE_TRIANGLES)
	gables.set_material(Kit.material(Kit.WALL))
	for z: float in [RECEIVING_END, DOCK.z]:
		var normal := Vector3(0, 0, -signf(z))
		Kit._triangle(gables, Vector3(-10, EAVES, z), Vector3(0, RIDGE, z), Vector3(10, EAVES, z), normal)

	var ends := MeshInstance3D.new()
	ends.name = "Gables"
	ends.mesh = gables.commit()
	ends.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(ends)

	var fixtures := Kit.Builder.new()
	for z: float in [-12.8, -8.4, -4.0, 0.4, 4.8, 8.8]:
		for x: float in [-5.8, 0.0, 5.8]:
			fixtures.box(Vector3(x, EAVES - 0.32, z), Vector3(2.25, 0.12, 0.22), Kit.STEEL)
			fixtures.box(Vector3(x, EAVES - 0.39, z), Vector3(2.15, 0.035, 0.17), Kit.IVORY)
		_light(world, Vector3(0, EAVES - 0.45, z), Color("e3eeff"), 0.27, 8.1)
	fixtures.build(world, "StripLights", false, true)


static func _beam(b: Kit.Builder, from: Vector3, to: Vector3, width: float) -> void:
	var along := to - from
	var turn := Basis(Vector3.BACK, atan2(-along.x, along.y))
	b.box((from + to) * 0.5, Vector3(width, along.length(), width), Kit.INK, 0.0, turn)


static func _loading_court(world: Node3D) -> void:
	var art := Kit.Builder.new()
	var apron_colour := Color("938b7e")
	var road_colour := Color("696c69")
	var length := COURT_END - DOCK.z
	world.box(world, "CourtSlab", Vector3(0, ROAD_Y - 0.16, DOCK.z + length * 0.5),
		Vector3(20, 0.32, length), road_colour)
	world.box(world, "DockFoundation", Vector3(0, ROAD_Y * 0.5, DOCK.z - 0.21),
		Vector3(20, -ROAD_Y, 0.41), apron_colour)
	var ramp_length := RAMP_END - DOCK.z
	var grade := atan2(-ROAD_Y, ramp_length)
	var ramp_size := Vector3(DOCK_WIDTH, 0.20, Vector2(ramp_length, ROAD_Y).length())
	var ramp_centre := Vector3(RAMP_X, ROAD_Y * 0.5, (DOCK.z + RAMP_END) * 0.5)
	var turn := Basis(Vector3.RIGHT, grade)
	var centre := ramp_centre - turn.y * ramp_size.y * 0.5
	var ramp: StaticBody3D = world.solid(world, "VehicleRamp", centre, ramp_size)
	ramp.basis = turn
	art.box(centre, ramp_size, apron_colour, 0.0, turn)
	for side: float in [-1.0, 1.0]:
		var edge := ramp_centre + Vector3(side * 1.25, 0, 0)
		var curb := edge + turn.y * 0.085
		var size := Vector3(0.10, 0.17, ramp_size.z)
		var curb_body: StaticBody3D = world.solid(world, "RampCurb", curb, size)
		curb_body.basis = turn
		art.box(curb, size, Kit.ENAMEL, Kit.LIGHT, turn)
		var stop := Vector3(side * 9.95, ROAD_Y + 0.47, DOCK.z + length * 0.5)
		world.box(world, "CourtSide", stop, Vector3(0.18, 0.94, length), apron_colour)
		Pieces.fence(art, Vector3(side * 10.02, ROAD_Y + 0.94, 18.35), PI * 0.5)
		var camera_edge: StaticBody3D = world.solid(world, "CourtSideCamera",
			Vector3(side * 10.02, ROAD_Y + 1.84, 18.35), Vector3(0.10, 1.8, 2.5))
		camera_edge.collision_layer = Props.CAMERA_LAYER
	world.box(world, "CourtBoundary", Vector3(0, ROAD_Y + 0.47, COURT_END), Vector3(20, 0.94, 0.18), apron_colour)
	var camera_end: StaticBody3D = world.solid(world, "CourtEndCamera",
		Vector3(0, ROAD_Y + 1.84, COURT_END + 0.09), Vector3(20, 1.8, 0.10))
	camera_end.collision_layer = Props.CAMERA_LAYER
	for x: float in [-8.75, -6.25, -3.75, -1.25, 1.25, 3.75, 6.25, 8.75]:
		Pieces.fence(art, Vector3(x, ROAD_Y + 0.94, COURT_END + 0.09))
	for x: float in [-8.0, -0.9, 1.6, 6.8, 9.2]:
		art.stripe(Vector3(x, ROAD_Y + 0.006, 14.4), Vector3(x, ROAD_Y + 0.006, 18.4), 0.063, Kit.IVORY_DARK)
	for x: float in [-1.3, 1.2, 3.7, 6.2, 8.7]:
		var seam := Vector3(x, ROAD_Y + 0.003, 20.6)
		art.box(seam, Vector3(2.48, 0.004, 0.028), Kit.MAST)
	for index: int in 18:
		art.box(Vector3(4.2 + 0.16 * (index - 8.5), ROAD_Y + 0.009, 14.45),
			Vector3(0.055, 0.015, 0.22), Kit.MAST, Kit.LIGHT)

	_trailer(world, art)
	_door_details(world, art, DOCK.x)
	_door_details(world, art, RAMP_X)
	_dock_task_light(world, art)
	_roadside(art)
	art.build(world, "LoadingCourt", false)
	Planting.build(world, Planting.CEDAR)
	_light(world, Vector3(DOCK.x, 2.6, 10.25), Color("ffeac9"), 0.36, 5.8)
	_light(world, Vector3(RAMP_X, 2.5, 13.05), Color("ffdeb1"), 0.83, 7.4)


static func _trailer(world: Node3D, art: Kit.Builder) -> void:
	var length := TRAILER_END - DOCK.z
	var z := DOCK.z + length * 0.5
	var skin := Color("929e9d")
	world.box(world, "TrailerDeck", Vector3(DOCK.x, -0.1, z), Vector3(DOCK_WIDTH, 0.2, length), Kit.PINE_DARK)
	world.box(world, "TrailerRoof", Vector3(DOCK.x, 2.83, z), Vector3(DOCK_WIDTH, 0.12, length), skin)
	world.box(world, "TrailerBulkhead", Vector3(DOCK.x, 1.39, TRAILER_END), Vector3(DOCK_WIDTH, 2.78, 0.15), skin)
	for side: float in [-1.0, 1.0]:
		var x := DOCK.x + side * 1.26
		world.box(world, "TrailerSide", Vector3(x, 1.39, z), Vector3(0.08, 2.78, length), skin)
		art.box(Vector3(x - side * 0.045, 0.32, z), Vector3(0.035, 0.16, length - 0.18), Kit.STEEL)
		for rib: int in 11:
			art.box(Vector3(x - side * 0.046, 1.62, 11.36 + rib * 0.68),
				Vector3(0.024, 2.23, 0.038), Kit.STEEL)
		for axle: float in [12.5, 13.32]:
			art.cylinder(Vector3(DOCK.x + side * 0.95, ROAD_Y + 0.32, axle), 0.32, 0.32,
				Kit.TIRE, 0.0, Basis(Vector3.FORWARD, PI * 0.5))
		art.box(Vector3(DOCK.x + side * 0.92, ROAD_Y * 0.5, 17.55),
			Vector3(0.10, -ROAD_Y, 0.17), Kit.MAST, Kit.LIGHT)
	for plank: int in 9:
		art.stripe(Vector3(DOCK.x + (plank - 4) * 0.25, 0.007, 11.37),
			Vector3(DOCK.x + (plank - 4) * 0.25, 0.007, TRAILER_END - 0.12), 0.013, Kit.PINE)
	art.box(Vector3(DOCK.x, 0.007, 11.15), Vector3(2.34, 0.013, 0.82), Kit.STEEL, Kit.LIGHT)
	_light(world, Vector3(DOCK.x, 2.5, 14), Color("d9e7f3"), 0.32, 6.3)


static func _door_details(world: Node3D, art: Kit.Builder, x: float) -> void:
	for side: float in [-1.0, 1.0]:
		var jamb := Vector3(x + side * 1.38, DOCK_HEIGHT * 0.5, DOCK.z + 0.15)
		art.box(jamb, Vector3(0.16, DOCK_HEIGHT, 0.18), Kit.TIRE, Kit.MEDIUM)
		art.box(jamb + Vector3.BACK * 0.10, Vector3(0.12, DOCK_HEIGHT - 0.10, 0.024), Kit.MAST)
		var rail := Vector3(x + side * 1.34, DOCK_HEIGHT - 0.04, 9.67)
		art.box(rail, Vector3(0.065, 0.09, 2.45), Kit.STEEL, Kit.LIGHT)
		var guard_offset := 1.72 if x == DOCK.x else 1.43
		var guard_z := 10.34 if x == DOCK.x else 10.73
		var guard := Vector3(x + side * guard_offset, 0, guard_z)
		Pieces.bollard(art, guard)
		var post: StaticBody3D = world.solid(world, "DockGuard", guard + Vector3.UP * 0.5, Vector3(0.18, 1, 0.18))
		post.set_meta("steel_contact", true)
		for bolt: float in [-0.075, 0.075]:
			art.cylinder(guard + Vector3(bolt, 0.019, bolt), 0.021, 0.022, Kit.STEEL, 0.0, Basis.IDENTITY, 8)
		art.box(guard + Vector3.UP * 0.012, Vector3(0.235, 0.024, 0.235), Kit.MAST, Kit.LIGHT)
		if x == DOCK.x:
			for mark: int in 3:
				var scuff := guard + Vector3(0.009 - mark * 0.007, 0.19 + 0.078 * mark, -0.090)
				art.box(scuff, Vector3(0.042 - mark * 0.006, 0.012, 0.003), Kit.MAST,
					0.0, Basis(Vector3.BACK, -0.16 + 0.09 * mark))
	art.box(Vector3(x, DOCK_HEIGHT - 0.07, 10.68), Vector3(2.57, 0.14, 0.39), Kit.STEEL, Kit.LIGHT)
	art.box(Vector3(x, DOCK_HEIGHT + 0.43, 11.21), Vector3(3.45, 0.13, 0.61), Kit.INK, Kit.LIGHT)


static func _dock_task_light(world: Node3D, art: Kit.Builder) -> void:
	var mount := Vector3(DOCK.x + 1.65, 2.95, DOCK.z - 0.18)
	var lamp := mount + Vector3.LEFT * 0.10 + Vector3.FORWARD * 0.28
	var direction := Vector3(DOCK.x - 0.12, 1.2, 13.05) - lamp
	var aim := Basis.looking_at(direction)
	art.box(mount, Vector3(0.19, 0.34, 0.06), Kit.MAST, Kit.LIGHT)
	var arm := lamp - mount
	var arm_basis := Basis(Quaternion(Vector3.UP, arm.normalized()))
	art.box((mount + lamp) * 0.5, Vector3(0.050, arm.length(), 0.060), Kit.ENAMEL, Kit.LIGHT, arm_basis)
	art.box(lamp, Vector3(0.22, 0.15, 0.14), Kit.MAST, Kit.LIGHT, aim)
	art.box(lamp + aim * Vector3.FORWARD * 0.073, Vector3(0.16, 0.093, 0.012), Kit.IVORY, 0.0, aim)
	_task_light(world, lamp + aim * Vector3.FORWARD * 0.085, aim, Color("ffe1b2"), 2.1, 6.5, 42.0)
	for tread: int in 5:
		for side: float in [-1.0, 1.0]:
			var at := Vector3(DOCK.x + side * (0.58 + 0.017 * tread), 0.013, 9.99 + tread * 0.128)
			art.stripe(at, at + Vector3(-side * 0.026, 0, 0.091), 0.12, Kit.MAST.lightened(0.08), 0.002)


static func _roadside(art: Kit.Builder) -> void:
	art.box(Vector3(0, ROAD_Y - 0.29, 28), Vector3(69, 0.20, 42), Color("817e6a"))
	art.box(Vector3(0, ROAD_Y - 0.15, 24), Vector3(59, 0.12, 3.9), Color("71716c"))
	for x: float in [-15.0, 2.0, 17.0]:
		var hall := Vector3(x, 1.95, 29.1)
		art.box(hall, Vector3(12.2, 5.0, 6.3), Kit.WALL)
		art.box(hall + Vector3.UP * 2.51, Vector3(12.4, 0.21, 6.5), Kit.INK)
		for panel: float in [-3.9, 0.0, 3.9]:
			art.box(hall + Vector3(panel, 1.55, -3.16), Vector3(2.3, 0.55, 0.035), Kit.INK_LIGHT)
	for x: float in [-8.4, 8.4]:
		art.cylinder(Vector3(x, 2.0, 21.3), 0.065, 5.1, Kit.MAST)
		art.box(Vector3(x, 4.49, 21.02), Vector3(0.25, 0.09, 0.65), Kit.INK, Kit.LIGHT)


static func traffic_wear(paint: Kit.Builder) -> void:
	var edge := Color("938c81")
	for x: float in [-0.59, 0.59]:
		for section: int in 22:
			var z := -13.45 + section * 0.53
			var drift := sin(z * 0.85) * 0.10
			paint.stripe(Vector3(x + drift, 0.002, z), Vector3(x + drift * 0.84, 0.002, z + 0.41),
				0.045 + absf(drift) * 0.17, edge, 0.002)
	for x: float in [-4.55, -3.45, 3.67, 4.73]:
		for section: int in 9:
			var z := 8.1 + section * 0.30
			paint.stripe(Vector3(x, 0.003, z), Vector3(x + sin(z) * 0.035, 0.003, z + 0.22),
				0.064, edge, 0.002)
	for i: int in 10:
		var at := Vector3(-7.3 + i * 0.12, 0.008, 8.94)
		paint.stripe(at, at + Vector3(0.24, 0, 0.24), 0.045, Kit.ENAMEL, 0.004)


static func _light(world: Node3D, at: Vector3, colour: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = colour
	lamp.light_energy = energy
	lamp.omni_range = reach
	world.add_child(lamp)


static func _task_light(world: Node3D, at: Vector3, aim: Basis, colour: Color,
		energy: float, reach: float, angle: float) -> void:
	var lamp := SpotLight3D.new()
	lamp.transform = Transform3D(aim, at)
	lamp.light_color = colour
	lamp.light_energy = energy
	lamp.spot_range = reach
	lamp.spot_angle = angle
	world.add_child(lamp)


static func stock_dock(parent: Node3D) -> void:
	for at: Vector3 in [Vector3(-9.04, 0.002, 7.90), Vector3(-9.04, 0.189, 7.90)]:
		Props.pallet(parent, at, PI * 0.5)
	Props.carton(parent, Vector3(-9.02, 0.002, 9.06), Vector3(0.68, 0.50, 0.66), 0.1, 25.0, true)
	var jack := Props.body("PalletJack", Vector3(8.82, 0.002, 9.73), 72.0, 0.56)
	for side: float in [-1.0, 1.0]:
		Props.box(jack, Vector3(0.13, 0.11, 0.95), Vector3(0.20 * side, 0.084, -0.305))
	Props.box(jack, Vector3(0.54, 0.28, 0.25), Vector3(0, 0.165, 0.23))
	var handle := Props.box(jack, Vector3(0.053, 0.49, 0.05), Vector3(0, 0.55, 0.27))
	handle.rotation.x = 0.14
	Props.box(jack, Vector3(0.33, 0.22, 0.046), Vector3(0, 0.865, 0.30))
	jack.add_child(JackArt.instantiate())
	Props.place(parent, jack)


static func stock_receiving(parent: Node3D) -> void:
	var mixed := Vector3(-6.45, 0.002, -14.15)
	Props.stocked_pallet(parent, mixed, 0.0, true, Props.StockFinish.MIXED)
	Props.carton(parent, mixed + Vector3(-0.206, 0.669, -0.085), Vector3(0.36, 0.29, 0.56),
		0.04, 27.0, true, Props.StockFinish.MIXED, true)
	var picked := Vector3(5.78, 0.002, -14.15)
	Props.pallet(parent, picked, 0.0)
	Props.carton(parent, picked + Vector3(0.166, Props.SLOT_HEIGHT + Props.DECK_THICKNESS + 0.002, -0.12),
		Vector3(0.43, 0.37, 0.55), 0.0, 38.0, true, Props.StockFinish.MIXED, true)
	Props.pallet(parent, Vector3(7.02, 0.002, -14.10), 0.12)


static func mark_check_in(paint: Kit.Builder, parent: Node3D, box: Rect2, desk: Vector3, include_desk := true) -> void:
	var front := Vector3(box.position.x, 0.017, box.position.y)
	var width := Vector3.RIGHT * box.size.x
	var depth := Vector3.BACK * box.size.y
	paint.stripe(front, front + width, 0.055, Kit.ENAMEL)
	paint.stripe(front + depth, front + depth + width, 0.055, Kit.ENAMEL)
	for offset: Vector3 in [Vector3.ZERO, width]:
		paint.stripe(front + offset, front + offset + depth, 0.055, Kit.ENAMEL)
	var floor_text := Kit.label("CHECK-IN", 0.26, Kit.IVORY, true, true)
	floor_text.position = front + width * 0.5 + depth * 0.22 + Vector3.UP * 0.003
	floor_text.rotate_y(PI)
	parent.add_child(floor_text)
	if not include_desk:
		return
	var station := Kit.Builder.new()
	station.box(desk + Vector3(0, 1.02, 0.10), Vector3(0.68, 0.11, 0.24), Kit.STEEL, Kit.LIGHT)
	station.box(desk + Vector3(0, 1.09, 0.08), Vector3(0.27, 0.02, 0.19), Kit.IVORY, Kit.LIGHT)
	station.box(desk + Vector3(0, 1.63, 0.19), Vector3(0.99, 0.35, 0.08), Kit.INK, Kit.LIGHT)
	station.build(parent, "CheckInStation", false)
	var sign := Kit.label("D2 CHECK-IN", 0.15, Kit.IVORY, false, true, false)
	sign.position = desk + Vector3(0, 1.63, 0.144)
	sign.rotation.y = PI
	parent.add_child(sign)


static func stock_contract(parent: Node3D, id: String) -> void:
	match id:
		"morning_receiving":
			Props.stocked_pallet(parent, Vector3(8.67, 0.002, -0.2), PI * 0.5, true)
			Props.roll_cage(parent, Vector3(-8.70, 0.002, 1.55), PI * 0.5)
		"dock_staging":
			Props.roll_cage(parent, Vector3(8.80, 0.002, 6.10), PI * 0.5)
			Props.stocked_pallet(parent, Vector3(-8.53, 0.002, 5.28), 0.0, true)
		"floor_returns":
			Props.roll_cage(parent, Vector3(-8.50, 0.002, 0.89), 0.18)
			Props.pallet(parent, Vector3(-8.65, 0.002, -1.25), PI * 0.5)
		"shelf_rotation":
			Props.roll_cage(parent, Vector3(8.56, 0.002, -2.75), PI * 0.5)
			Props.stocked_pallet(parent, Vector3(8.58, 0.002, -0.85), PI * 0.5, false)
		"shelf_top_up":
			Props.pallet(parent, Vector3(8.66, 0.002, 3.6), PI * 0.5)
			Props.roll_cage(parent, Vector3(8.75, 0.002, 8.10), PI * 0.5)
		"cedar_route":
			Props.roll_cage(parent, Vector3(-8.60, 0.002, -2.10), PI * 0.5)
			Props.stocked_pallet(parent, Vector3(8.60, 0.002, -6.9), PI * 0.5, true)


static func freight_floor(at: Vector3) -> float:
	if at.z < DOCK.z or (at.z <= TRAILER_END and absf(at.x - DOCK.x) <= DOCK_WIDTH * 0.5):
		return 0.0
	if absf(at.x - RAMP_X) <= DOCK_WIDTH * 0.5:
		return ROAD_Y * clampf(inverse_lerp(DOCK.z, RAMP_END, at.z), 0.0, 1.0)
	return ROAD_Y


static func contains_freight(at: Vector3) -> bool:
	if absf(at.x) > 10.5 or at.z < RECEIVING_END - 0.5 or at.z > COURT_END + 0.5:
		return false
	var floor_y := ROAD_Y if at.z >= DOCK.z - 0.1 else 0.0
	return at.y >= floor_y - 0.5


static func mark_inbound(art: Kit.Builder, parent: Node3D, pickups: Array) -> void:
	var first: Vector3 = pickups[1]
	var last: Vector3 = pickups[2]
	var min_x := first.x - 0.68
	var max_x := last.x + 0.68
	var rear := first.z - 0.61
	var front := first.z + 0.67
	var height := 0.018
	for x: float in [min_x, first.x * 0.5, last.x * 0.5, max_x]:
		art.stripe(Vector3(x, height, rear), Vector3(x, height, front), 0.055, Kit.ENAMEL)
	art.stripe(Vector3(min_x, height, rear), Vector3(max_x, height, rear), 0.055, Kit.ENAMEL)
	var tag := Kit.label("INBOUND", 0.34, Kit.ENAMEL, true, true)
	tag.rotation.x = -PI * 0.5
	tag.position = Vector3(0, height + 0.004, front + 0.28)
	parent.add_child(tag)


static func build_packing_area(world: Node3D, parent: Node3D) -> void:
	var area := Kit.Builder.new()
	var bench := Vector3(-8.82, 0, 9.97)
	world.solid(parent, "PackingBench", bench + Vector3.UP * 0.95, Vector3(2.1, 0.09, 0.64))
	world.solid(parent, "BenchShelf", bench + Vector3.UP * 0.23, Vector3(2.0, 0.046, 0.58))
	area.box(bench + Vector3.UP * 0.95, Vector3(2.1, 0.09, 0.64), Kit.IVORY_DARK, Kit.LIGHT)
	area.box(bench + Vector3.UP * 0.23, Vector3(2.0, 0.046, 0.58), Kit.STEEL)
	for x: float in [-0.95, 0, 0.95]:
		for z: float in [-0.25, 0.25]:
			var post := bench + Vector3(x, 0.46, z)
			var size := Vector3(0.067, 0.90, 0.067)
			area.box(post, size, Kit.INK)
			world.solid(parent, "BenchLeg", post, size)
	_packing_supplies(area, bench)
	area.box(bench + Vector3(0.37, 1.02, -0.04), Vector3(0.54, 0.055, 0.44), Kit.MAST, Kit.LIGHT)
	area.box(bench + Vector3(0.37, 1.20, 0.16), Vector3(0.20, 0.13, 0.08), Kit.INK, Kit.LIGHT)
	area.box(bench + Vector3(0.37, 1.20, 0.113), Vector3(0.14, 0.046, 0.012), Kit.ENAMEL)
	area.box(bench + Vector3(0.37, 1.091, 0.15), Vector3(0.044, 0.087, 0.054), Kit.STEEL, Kit.LIGHT)
	area.box(bench + Vector3(0.86, 1.08, 0.12), Vector3(0.28, 0.18, 0.24), Kit.MAST, Kit.LIGHT)
	area.box(bench + Vector3(0.86, 1.10, -0.009), Vector3(0.18, 0.019, 0.020), Kit.INK_DEEP)
	area.box(bench + Vector3(0.86, 1.088, -0.064), Vector3(0.15, 0.006, 0.12), Kit.IVORY)
	var lamp := bench + Vector3(0.02, 1.75, 0.13)
	for x: float in [-0.79, 0.79]:
		area.box(lamp + Vector3(x, 0, 0.08), Vector3(0.038, 0.048, 0.16), Kit.STEEL)
	area.box(lamp, Vector3(1.66, 0.095, 0.14), Kit.INK, Kit.LIGHT)
	area.box(lamp + Vector3.DOWN * 0.053, Vector3(1.50, 0.014, 0.10), Kit.IVORY)
	var aim := Basis(Vector3.RIGHT, -PI * 0.43)
	_task_light(parent, lamp + Vector3.DOWN * 0.067, aim, Color("fff0d5"), 1.12, 2.7, 63.0)
	var board_centre := bench + Vector3(0, 2.08, 0.29)
	for x: float in [-0.79, 0.79]:
		area.box(bench + Vector3(x, 1.53, 0.29), Vector3(0.045, 1.10, 0.045), Kit.STEEL)
	Kit.wall_sign(parent, area, "WEIGH & LABEL", board_centre, Vector2(1.88, 0.42), 0.30, PI)
	# Camera-only box, padded past the sign board so the chase camera pulls in front of it.
	# It goes on the court's existing camera body: a new body shifts the physics body order
	# and changes how scripted runs elsewhere in the warehouse play out.
	var camera_body := parent.get_node_or_null("CourtEndCamera") as StaticBody3D
	if camera_body:
		var board := CollisionShape3D.new()
		board.name = "PackingSignCamera"
		var shape := BoxShape3D.new()
		shape.size = Vector3(2.08, 0.62, 0.16)
		board.shape = shape
		board.position = board_centre - camera_body.position
		camera_body.add_child(board)
	area.build(parent, "PackingStation")


static func _packing_supplies(art: Kit.Builder, bench: Vector3) -> void:
	var carton := bench + Vector3(-0.53, 0.997, -0.015)
	art.box(carton + Vector3.UP * 0.010, Vector3(0.46, 0.020, 0.32), Kit.CARTON)
	for side: float in [-1.0, 1.0]:
		art.box(carton + Vector3(side * 0.225, 0.108, 0), Vector3(0.015, 0.196, 0.32), Kit.CARTON)
		art.box(carton + Vector3(0, 0.108, side * 0.154), Vector3(0.435, 0.196, 0.013), Kit.CARTON)
	var flap := Basis(Vector3.RIGHT, -0.34)
	art.box(carton + Vector3(0, 0.224, 0.198), Vector3(0.452, 0.012, 0.096), Kit.PINE_DARK, 0.0, flap)
	var tape := Basis(Vector3.RIGHT, PI * 0.5)
	for x: float in [-0.14, -0.025]:
		art.ring(bench + Vector3(x, 1.050, -0.16), 0.045, 0.020, Kit.TAPE, tape)
	for i: int in 5:
		var panel := bench + Vector3(0.50 + 0.013 * i, 0.265 + 0.024 * i, -0.015)
		art.box(panel, Vector3(0.72, 0.024, 0.49), Kit.CARTON.darkened(0.024 * (i % 3)),
			0.0, Basis(Vector3.UP, -0.045 + i * 0.022))
	for i: int in 3:
		art.box(bench + Vector3(-0.52, 0.2995 + i * 0.093, 0), Vector3(0.68, 0.093, 0.44),
			Kit.PINE_DARK, Kit.LIGHT)
