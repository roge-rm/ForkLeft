extends Node3D

const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const Warehouse := preload("res://scripts/warehouse.gd")
const Crossing := preload("res://scripts/crossing.gd")

const CENTRE := 30.0
const LOAD_MASS := 650.0
const PLAYER_START := Vector3(27, 0.407, 3.2)
const PLAYER_PICKUP := Vector3(27, 0, -5.1)
const PLAYER_BAY := Vector3(27, 0, 5.7)
const RIVAL_START := Vector3(33, 0.407, 3.2)
const RIVAL_PICKUP := Vector3(33, 0, -5.1)
const RIVAL_BAY := Vector3(33, 0, 5.7)

var crossing: Crossing


func _ready() -> void:
	var builder := Warehouse.new()
	var floor := builder.solid(self, "YardFloor", Vector3(CENTRE, -0.15, 0), Vector3(20, 0.3, 22))
	var slab := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(20, 0.3, 22)
	mesh.material = Kit.floor_material(Kit.YARD_CONCRETE, 5.0)
	slab.mesh = mesh
	slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floor.add_child(slab)

	var terrain := Kit.Builder.new()
	for x: float in [20.1, 39.9]:
		builder.solid(self, "SideFence", Vector3(x, 0.75, 0), Vector3(0.18, 1.5, 22))
		for z: float in range(-10, 11, 2):
			Pieces.fence(terrain, Vector3(x, 0, z), PI * 0.5)
	for z: float in [-10.9, 10.9]:
		builder.solid(self, "EndFence", Vector3(CENTRE, 0.75, z), Vector3(20, 1.5, 0.18))
		for x: float in range(21, 40, 2):
			Pieces.fence(terrain, Vector3(x, 0, z))
	for centre: Vector3 in [Vector3(23, 0, -8.8), Vector3(37, 0, -8.8), Vector3(22, 0, 8.5), Vector3(38, 0, 8.5)]:
		Pieces.container(terrain, centre, Kit.INK if centre.z < 0.0 else Kit.IVORY_DARK)
		builder.solid(self, "Container", centre + Vector3(0, 1.15, 0), Vector3(4.0, 2.3, 1.92))
	for x: float in [24.9, 35.1]:
		for z: float in [-2.2, 0.9]:
			Pieces.bollard(terrain, Vector3(x, 0, z))
	terrain.build(self, "YardKit")

	var paint := Kit.Builder.new()
	for z: float in [Crossing.CROSS_Z - 0.75, Crossing.CROSS_Z + 0.75]:
		for x: float in range(21, 40):
			paint.stripe(Vector3(x - 0.20, 0.021, z), Vector3(x + 0.32, 0.021, z), 0.10, Kit.IVORY)
	for lane: float in [PLAYER_START.x, RIVAL_START.x]:
		for end: float in [-2.20, 0.90]:
			paint.stripe(Vector3(lane - 1.2, 0.025, end), Vector3(lane + 1.2, 0.025, end), 0.18, Kit.ENAMEL)
	# Rival bay: ivory outline with solid L corners, like the player's bay.
	for side: float in [-1.0, 1.0]:
		paint.stripe(RIVAL_BAY + Vector3(side * 1.32, 0.024, -1.1),
			RIVAL_BAY + Vector3(side * 1.32, 0.024, 1.1), 0.06, Kit.IVORY)
		paint.stripe(RIVAL_BAY + Vector3(-1.32, 0.024, side * 1.1),
			RIVAL_BAY + Vector3(1.32, 0.024, side * 1.1), 0.06, Kit.IVORY)
		for z: float in [-1.0, 1.0]:
			var corner := RIVAL_BAY + Vector3(side * 1.32, 0.026, z * 1.1)
			paint.box(corner - Vector3(side * 0.2, 0, 0), Vector3(0.4, 0.012, 0.13), Kit.IVORY)
			paint.box(corner - Vector3(0, 0, z * 0.2), Vector3(0.13, 0.012, 0.4), Kit.IVORY)
	paint.build(self, "CrossingPaint", false, true)
	var rival_number := Kit.label("32", 0.8, Kit.IVORY, true, true)
	rival_number.rotation.y = PI
	rival_number.position = RIVAL_BAY + Vector3(0, 0.03, 0.25)
	add_child(rival_number)
	for z: float in [1.0, -2.3]:
		var sign := Kit.label("CROSSING", 0.32, Kit.INK, false, false, false)
		sign.outline_size = 12
		sign.outline_modulate = Kit.IVORY
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign.position = Vector3(CENTRE, 1.15, z)
		add_child(sign)
	var bay := Kit.label("RIVAL · BAY 32", 0.36, Kit.INK, false, false, false)
	bay.outline_size = 12
	bay.outline_modulate = Kit.IVORY
	bay.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bay.position = RIVAL_BAY + Vector3(0, 1.10, 1.52)
	add_child(bay)
	crossing = Crossing.new()
	crossing.name = "Traffic"
	add_child(crossing)
	builder.free()
