extends Node3D

const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const Warehouse := preload("res://scripts/warehouse.gd")
const Crossing := preload("res://scripts/crossing.gd")
const FreightYard := preload("res://art/kit/freight_yard.gd")
const TransferApron := preload("res://art/kit/transfer_apron.gd")
const Props := preload("res://scripts/scenery_props.gd")

const CENTRE := 30.0
const SHED := FreightYard.SHED
const LOAD_MASS := 650.0
const PLAYER_START := Vector3(27, 0.407, 3.2)
const PLAYER_PICKUP := Vector3(27, 0, -5.1)
const PLAYER_BAY := Vector3(27, 0, 5.7)
const RIVAL_START := Vector3(33, 0.407, 3.2)
const RIVAL_PICKUP := Vector3(33, 0, -5.1)
const RIVAL_BAY := Vector3(33, 0, 5.7)
const CONTAINERS := [Vector3(23, 0, -7.7), Vector3(37, 0, -7.7), Vector3(22, 0, 7.7), Vector3(38, 0, 7.7)]

var contract_site := false
var crossing: Crossing
var _props: Node3D
var _rough_apron: Node3D


func _ready() -> void:
	var builder := Warehouse.new()
	var floor := builder.solid(self, "YardFloor", Vector3(CENTRE, -0.15, 0), Vector3(20, 0.3, 22))
	if contract_site:
		FreightYard.surface(floor)
	else:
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
		var panel_centres: Array = range(21, 40, 2)
		if contract_site and z < 0.0:
			panel_centres = [21.25, 23.75, 26.25, 33.75, 36.25, 38.75]
		for x: float in panel_centres:
			Pieces.fence(terrain, Vector3(x, 0, z))
	terrain.build(self, "YardKit")
	_build_props()
	if contract_site:
		FreightYard.build(self)

	var paint := Kit.Builder.new()
	var road_half := FreightYard.ROAD_HALF if contract_site else 0.75
	for z: float in [Crossing.CROSS_Z - road_half, Crossing.CROSS_Z + road_half]:
		for x: float in range(21, 40):
			paint.stripe(Vector3(x - 0.20, 0.021, z), Vector3(x + 0.32, 0.021, z), 0.10, Kit.IVORY)
	var crossing_stops := [-2.2, 0.9]
	var approach_lanes := [PLAYER_START.x, RIVAL_START.x]
	if contract_site:
		crossing_stops = [Crossing.CROSS_Z - 2.65, Crossing.CROSS_Z + 2.65]
		approach_lanes = [27.0, 30.0, 33.4]
	for lane: float in approach_lanes:
		for end: float in crossing_stops:
			paint.stripe(Vector3(lane - 1.2, 0.025, end), Vector3(lane + 1.2, 0.025, end), 0.18, Kit.ENAMEL)
	if not contract_site:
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
		var rival_number := Kit.label("32", 0.8, Kit.IVORY, true, true)
		rival_number.rotation.y = PI
		rival_number.position = RIVAL_BAY + Vector3(0, 0.03, 0.25)
		add_child(rival_number)
	paint.build(self, "CrossingPaint", false, true)
	if not contract_site:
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


func set_rough_apron(active: bool) -> void:
	if active and _rough_apron == null:
		_rough_apron = TransferApron.build(self)
	if _rough_apron == null:
		return
	_rough_apron.visible = active
	for strip: Node in _rough_apron.get_children():
		if strip is StaticBody3D:
			strip.collision_layer = 1 if active else 0


func reset_props(active: bool) -> void:
	Props.reset(_props, active)


func wake_props_near(at: Vector3) -> void:
	Props.wake_near(_props, at)


func _build_props() -> void:
	_props = Node3D.new()
	_props.name = "Props"
	add_child(_props)
	for at: Vector3 in CONTAINERS:
		var container := Props.body("Container", at, 1670.0, 0.52, true)
		Props.box(container, Vector3(2.44, 2.6, 6.06), Vector3.UP * 1.3)
		var art := Kit.Builder.new()
		Pieces.container(art, Vector3.ZERO, Kit.INK if at.z < 0.0 else Kit.IVORY_DARK)
		art.build(container, "Container")
		Props.place(_props, container)
	for x: float in [24.9, 35.1]:
		for z: float in [-2.2, 0.9]:
			var post := Props.body("LooseBollard", Vector3(x, 0, z), 23.0, 0.55)
			Props.box(post, Vector3(0.18, 1.02, 0.18), Vector3.UP * 0.51)
			Props.box(post, Vector3(0.42, 0.08, 0.40), Vector3.UP * 0.04)
			var art := Kit.Builder.new()
			Pieces.bollard(art, Vector3.ZERO)
			art.box(Vector3.UP * 0.04, Vector3(0.42, 0.08, 0.40), Kit.TIRE)
			art.build(post, "Bollard")
			Props.place(_props, post)
	for x: float in [22.6, 37.4]:
		Props.stocked_pallet(_props, Vector3(x, 0.004, 2.7), 0.0, true)
		Props.barrier(_props, Vector3(x, 0, -2.45))
	if contract_site:
		for level: int in 3:
			Props.pallet(_props, Vector3(22.8, 0.002 + 0.187 * level, -3.53), PI * 0.5)
		Props.roll_cage(_props, Vector3(37.45, 0.002, 1.42), PI * 0.5)
		FreightYard.stock_equipment(_props)
