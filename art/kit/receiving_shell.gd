extends RefCounted

const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const Props := preload("res://scripts/scenery_props.gd")

const EAVES := 6.2
const RIDGE := 7.25
const DOCK := Vector3(-4.0, 0.0, 11.0)
const DOCK_WIDTH := 2.6
const DOCK_HEIGHT := 3.7
const APRON_END := 14.35
const PANEL_SEAM := Color("b7b2a8")


static func build(world: Node3D) -> void:
	var walls := Kit.Builder.new()
	_wall(world, walls, "NorthWall", Vector3(0, EAVES * 0.5, -11), Vector3(20, EAVES, 0.3))
	for side: float in [-1.0, 1.0]:
		var label := "WestWall" if side < 0.0 else "EastWall"
		_wall(world, walls, label, Vector3(side * 10, EAVES * 0.5, 0), Vector3(0.3, EAVES, 22))
		for z: float in [-7.0, -3.0, 1.0, 5.0, 9.0]:
			Pieces.column(walls, Vector3(side * 9.79, 0, z), EAVES)

	var left := DOCK.x - DOCK_WIDTH * 0.5
	var right := DOCK.x + DOCK_WIDTH * 0.5
	_wall(world, walls, "SouthWestWall", Vector3((-10 + left) * 0.5, EAVES * 0.5, 11),
		Vector3(10 + left, EAVES, 0.3))
	_wall(world, walls, "SouthEastWall", Vector3((10 + right) * 0.5, EAVES * 0.5, 11),
		Vector3(10 - right, EAVES, 0.3))
	_wall(world, walls, "DockHeader", DOCK + Vector3.UP * (EAVES + DOCK_HEIGHT) * 0.5,
		Vector3(DOCK_WIDTH, EAVES - DOCK_HEIGHT, 0.3))
	for x: float in [-8.0, -2.0, 2.0, 6.0]:
		for z: float in [-10.79, 10.79]:
			Pieces.column(walls, Vector3(x, 0, z), EAVES)
	walls.build(world, "ShellArt", false)

	_roof(world)
	_dock(world)
	Pieces.dock_door(world, "DockNorth", Vector3(0, 0, -10.84), Vector3.BACK, "D1")
	Pieces.dock_door(world, "DockSouthEast", Vector3(4.2, 0, 10.84), Vector3.FORWARD, "D3")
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
	art.box(Vector3(0, 3.72, -10.81), Vector3(19.55, 0.075, 0.11), Kit.INK_LIGHT)
	for x: float in [-6.05, 1.92, 7.31]:
		art.box(Vector3(x, 2.55, -10.80), Vector3(0.075, 2.32, 0.09), Kit.INK_LIGHT)
		art.box(Vector3(x, 1.42, -10.73), Vector3(0.27, 0.40, 0.16), Kit.MAST, Kit.LIGHT)
		art.box(Vector3(x, 1.46, -10.637), Vector3(0.105, 0.095, 0.024), Kit.ENAMEL)
	for x: float in [-6.34, -2.20, 2.35]:
		var control := Vector3(x, 1.28, 10.77)
		art.box(control, Vector3(0.26, 0.35, 0.12), Kit.MAST, Kit.LIGHT)
		art.box(control + Vector3(0, 0.065, -0.067), Vector3(0.085, 0.085, 0.024), Kit.ENAMEL)
		art.box(control + Vector3(0, -0.067, -0.067), Vector3(0.065, 0.065, 0.024), Kit.IVORY)
	for point: Vector3 in [Vector3(-9.73, 0.96, -0.83), Vector3(9.73, 0.96, 8.12)]:
		art.cylinder(point, 0.10, 0.37, Kit.HOSE)
		art.cylinder(point + Vector3.UP * 0.21, 0.056, 0.068, Kit.STEEL)
		art.box(point + Vector3(0, 0.25, 0.04), Vector3(0.11, 0.034, 0.18), Kit.INK)
	art.build(world, "Workstations", false)
	var receiving := Kit.label("CEDAR WHOLESALE  /  RECEIVING", 0.72, Kit.INK, false, false, false)
	receiving.position = Vector3(0, 4.65, -10.79)
	world.add_child(receiving)
	var loading := Kit.label("OUTBOUND  /  DOCKS", 0.62, Kit.INK, false, false, false)
	loading.position = Vector3(3.7, 4.69, 10.79)
	loading.rotation.y = PI
	world.add_child(loading)


static func _wall(world: Node3D, art: Kit.Builder, label: String, at: Vector3, size: Vector3) -> void:
	world.solid(world, label, at, size)
	Pieces.wall(art, at, size)
	if size.x < 0.4:
		var x := at.x - signf(at.x) * size.x * 0.5
		for z: int in range(-9, 10, 2):
			art.box(Vector3(x, 4.46, z), Vector3(0.012, 2.75, 0.027), PANEL_SEAM)
		return
	var z := at.z - signf(at.z) * size.z * 0.5
	var count := floori(size.x / 1.65)
	for panel: int in range(1, count):
		var x := at.x + size.x * (float(panel) / count - 0.5)
		art.box(Vector3(x, 4.46, z), Vector3(0.027, 2.75, 0.012), PANEL_SEAM)


static func _roof(world: Node3D) -> void:
	var roof := Kit.Builder.new()
	var slope := atan2(RIDGE - EAVES, 10.0)
	for side: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.BACK, -side * slope)
		var span := Vector3(Vector2(10, RIDGE - EAVES).length(), 0.16, 22.4)
		var centre := Vector3(side * 5, (RIDGE + EAVES) * 0.5, 0)
		roof.box(centre, span, Kit.WALL, 0.0, turn)
		var collider: StaticBody3D = world.solid(world, "RoofWest" if side < 0 else "RoofEast", centre, span)
		collider.basis = turn
		for index: int in range(1, 5):
			var x := side * index * 2.0
			roof.box(Vector3(x, RIDGE - absf(x) * (RIDGE - EAVES) / 10.0 - 0.17, 0),
				Vector3(0.12, 0.18, 22), Kit.STEEL)
	for z: float in [-11.0, -6.6, -2.2, 2.2, 6.6, 11.0]:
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
	for z: float in [-11.0, 11.0]:
		var normal := Vector3(0, 0, -signf(z))
		Kit._triangle(gables, Vector3(-10, EAVES, z), Vector3(0, RIDGE, z), Vector3(10, EAVES, z), normal)

	var ends := MeshInstance3D.new()
	ends.name = "Gables"
	ends.mesh = gables.commit()
	ends.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(ends)

	var fixtures := Kit.Builder.new()
	for z: float in [-6.6, 2.2, 6.6]:
		for x: float in [-5.8, 0.0, 5.8]:
			fixtures.box(Vector3(x, EAVES - 0.32, z), Vector3(2.25, 0.12, 0.22), Kit.STEEL)
			fixtures.box(Vector3(x, EAVES - 0.39, z), Vector3(2.15, 0.035, 0.17), Kit.IVORY)
		_light(world, Vector3(0, EAVES - 0.45, z), Color("fff2df"), 0.23, 10.5)
	fixtures.build(world, "StripLights", false, true)


static func _beam(b: Kit.Builder, from: Vector3, to: Vector3, width: float) -> void:
	var along := to - from
	var turn := Basis(Vector3.BACK, atan2(-along.x, along.y))
	b.box((from + to) * 0.5, Vector3(width, along.length(), width), Kit.INK, 0.0, turn)


static func _dock(world: Node3D) -> void:
	Pieces.dock_door(world, "DockSouthWest", Vector3(DOCK.x, 0, 10.84), Vector3.FORWARD, "D2", true, DOCK_HEIGHT)
	world.box(world, "DockApron", Vector3(DOCK.x, -0.15, 12.65), Vector3(3.85, 0.3, 3.5), Kit.YARD_CONCRETE)
	var seal := Kit.Builder.new()
	for side: float in [-1.0, 1.0]:
		var jamb := DOCK + Vector3(side * 1.39, DOCK_HEIGHT * 0.5, 0.21)
		seal.box(jamb, Vector3(0.23, DOCK_HEIGHT, 0.26), Kit.TIRE, Kit.MEDIUM)
		world.solid(world, "DockSeal", jamb, Vector3(0.23, DOCK_HEIGHT, 0.26))
		var guard := DOCK + Vector3(side * 1.72, 0, -0.48)
		Pieces.bollard(seal, guard)
		var post: StaticBody3D = world.solid(world, "DockGuard", guard + Vector3.UP * 0.5, Vector3(0.18, 1, 0.18))
		post.set_meta("steel_contact", true)
		var rail := DOCK + Vector3(side * 1.93, 0.49, 1.83)
		world.box(world, "ApronRail", rail, Vector3(0.15, 0.98, 3.5), Kit.INK)
	seal.box(DOCK + Vector3(0, DOCK_HEIGHT + 0.14, 0.21), Vector3(3.0, 0.28, 0.26), Kit.TIRE, Kit.MEDIUM)
	seal.build(world, "DockSealArt", false)
	world.box(world, "ApronStop", Vector3(DOCK.x, 0.43, APRON_END), Vector3(3.82, 0.86, 0.2), Kit.IVORY_DARK)
	_light(world, DOCK + Vector3(0, 2.10, 0.20), Color("e4eeff"), 0.62, 5.75)


static func _light(world: Node3D, at: Vector3, colour: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = colour
	lamp.light_energy = energy
	lamp.omni_range = reach
	world.add_child(lamp)


static func stock_dock(parent: Node3D) -> void:
	for at: Vector3 in [Vector3(-8.95, 0.002, 8.65), Vector3(-8.95, 0.189, 8.65)]:
		Props.pallet(parent, at, PI * 0.5)
	Props.carton(parent, Vector3(-9.04, 0.002, 9.76), Vector3(0.68, 0.50, 0.66), 0.1, 25.0, true)
	var jack := Props.body("PalletJack", Vector3(8.82, 0.002, 9.73), 72.0, 0.56)
	var art := Kit.Builder.new()
	for side: float in [-1.0, 1.0]:
		var tine := Vector3(0.20 * side, 0.08, -0.32)
		var size := Vector3(0.13, 0.12, 0.98)
		Props.box(jack, size, tine)
		art.box(tine, size, Kit.ENAMEL, Kit.LIGHT)
		art.cylinder(Vector3(0.20 * side, 0.07, 0.24), 0.07, 0.07, Kit.TIRE, 0,
			Basis(Vector3.FORWARD, PI * 0.5))
	var base := Vector3(0, 0.15, 0.23)
	Props.box(jack, Vector3(0.54, 0.28, 0.22), base)
	art.box(base, Vector3(0.54, 0.28, 0.22), Kit.ENAMEL, Kit.LIGHT)
	Props.box(jack, Vector3(0.31, 0.81, 0.12), Vector3(0, 0.56, 0.30))
	art.cylinder(Vector3(0, 0.55, 0.30), 0.026, 0.77, Kit.MAST)
	art.box(Vector3(0, 0.93, 0.30), Vector3(0.31, 0.07, 0.08), Kit.MAST, Kit.LIGHT)
	art.build(jack, "JackArt")
	Props.place(parent, jack)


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


static func in_dock_apron(at: Vector3) -> bool:
	return absf(at.x - DOCK.x) < 2.0 and at.z >= DOCK.z and at.z < APRON_END + 0.35
