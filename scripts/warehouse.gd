extends Node3D

const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const FLOOR := Kit.CONCRETE
const WALL := Kit.WALL
const RACK := Kit.INK
const PAINT := Kit.IVORY

@onready var racks: Node3D = $Racks


func _ready() -> void:
	solid(self, "Floor", Vector3(0, -0.15, 0), Vector3(20, 0.3, 22))
	var floor_art := MeshInstance3D.new()
	floor_art.name = "FloorArt"
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(20, 0.3, 22)
	floor_mesh.material = Kit.floor_material()
	floor_art.mesh = floor_mesh
	floor_art.position = Vector3(0, -0.15, 0)
	floor_art.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_art)

	var shell := Kit.Builder.new()
	var walls := {
		"NorthWall": [Vector3(0, 1.4, -11), Vector3(20, 2.8, 0.3)],
		"SouthWall": [Vector3(0, 1.4, 11), Vector3(20, 2.8, 0.3)],
		"WestWall": [Vector3(-10, 1.4, 0), Vector3(0.3, 2.8, 22)],
		"EastWall": [Vector3(10, 1.4, 0), Vector3(0.3, 2.8, 22)],
	}
	for label: String in walls:
		solid(self, label, walls[label][0], walls[label][1])
		Pieces.wall(shell, walls[label][0], walls[label][1])
	for x: float in [-6.0, -2.0, 2.0, 6.0]:
		for z: float in [-10.88, 10.88]:
			Pieces.column(shell, Vector3(x, 0, z), 2.8)
	for z: float in [-7.0, -3.0, 1.0, 5.0, 9.0]:
		for x: float in [-9.88, 9.88]:
			Pieces.column(shell, Vector3(x, 0, z), 2.8)
	shell.build(self, "ShellArt", false)
	Pieces.dock_door(self, "DockNorth", Vector3(0, 0, -10.85), Vector3.BACK, "D1")
	Pieces.dock_door(self, "DockSouthWest", Vector3(-4.0, 0, 10.85), Vector3.FORWARD, "D2")
	Pieces.dock_door(self, "DockSouthEast", Vector3(4.2, 0, 10.85), Vector3.FORWARD, "D3")

	solid(racks, "WestRack", Vector3(-3.2, 1.1, -3.5), Vector3(2.1, 2.2, 6))
	solid(racks, "EastRack", Vector3(3.2, 1.1, -3.5), Vector3(2.1, 2.2, 6))
	solid(racks, "YardIsland", Vector3(3.2, 0.65, 4.8), Vector3(2.1, 1.3, 3))
	Pieces.rack_block(racks, "WestRackArt", Vector3(-3.2, 1.1, -3.5), Vector3(2.1, 2.2, 6), 1.0, 3,
		[1.05, 2.1], "C", 1)
	Pieces.rack_block(racks, "EastRackArt", Vector3(3.2, 1.1, -3.5), Vector3(2.1, 2.2, 6), -1.0, 3,
		[1.05, 2.1], "C", 4)
	Pieces.rack_block(racks, "YardIslandArt", Vector3(3.2, 0.65, 4.8), Vector3(2.1, 1.3, 3), -1.0, 2,
		[1.2])

	# Ivory floor plan: aisle edges, dock lane and a dashed cross aisle.
	var paint := Kit.Builder.new()
	for x: float in [-2.0, 2.0]:
		paint.box(Vector3(x, 0.005, -3.5), Vector3(0.08, 0.01, 7.2), PAINT)
	for x: float in [-1.55, 1.55]:
		paint.box(Vector3(x, 0.005, -8.4), Vector3(0.08, 0.01, 3), PAINT)
	paint.box(Vector3(0, 0.005, -9.85), Vector3(3.2, 0.01, 0.08), PAINT)
	for x: float in [-7, -5, -3, -1, 1, 3, 5, 7]:
		paint.box(Vector3(x, 0.006, 2), Vector3(1.05, 0.01, 0.08), PAINT)
	paint.build(self, "FloorPaint", false, true)
	# Aisle letter stencilled at the aisle mouth, read when driving towards -Z.
	var aisle := Kit.label("C", 1.1, Kit.IVORY, true, true)
	aisle.position = Vector3(-1.05, 0.012, -0.2)
	add_child(aisle)


## Static box with collision only, on layer 1.
func solid(parent: Node3D, label: String, centre: Vector3, dimensions: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collision.shape = shape
	body.add_child(collision)
	body.position = centre
	parent.add_child(body)
	return body


## Box drawn with the kit's soft material. Solid boxes also get collision and a bevel.
func box(parent: Node3D, label: String, centre: Vector3, dimensions: Vector3, colour: Color, solid_box: bool = true) -> Node3D:
	var item: Node3D = solid(parent, label, centre, dimensions) if solid_box else Node3D.new()
	if not solid_box:
		item.name = label
		item.position = centre
		parent.add_child(item)
	var art := Kit.Builder.new()
	art.box(Vector3.ZERO, dimensions, colour, Kit.LIGHT if solid_box else 0.0)
	art.build(item, "Art", solid_box)
	return item
