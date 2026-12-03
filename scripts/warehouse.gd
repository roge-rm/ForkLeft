extends Node3D

const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const Props := preload("res://scripts/scenery_props.gd")
const RackFrame := preload("res://scripts/rack_frame.gd")
const Shell := preload("res://art/kit/receiving_shell.gd")
const Contracts := preload("res://scripts/contracts.gd")
const PAINT := Kit.IVORY

@onready var racks: Node3D = $Racks
var _switchback_racks: Node3D
var _dock_equipment: Node3D
var _high_bay: Node3D
var _high_rack_points: Array = []


func _ready() -> void:
	solid(self, "Floor", Vector3(0, -0.15, -2), Vector3(20, 0.3, 26))
	var floor_art := MeshInstance3D.new()
	floor_art.name = "FloorArt"
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(20, 0.3, 26)
	floor_mesh.material = Kit.floor_material()
	floor_art.mesh = floor_mesh
	floor_art.position = Vector3(0, -0.15, -2)
	floor_art.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_art)

	Shell.build(self)
	_dock_equipment = Node3D.new()
	_dock_equipment.name = "DockEquipment"
	add_child(_dock_equipment)
	Shell.stock_dock(_dock_equipment)

	_rack_row("WestRack", Vector3(-3.2, 0, -3.5), Vector3(2.1, 3.6, 6), 1.0, 3,
		[1.05, 2.25, 3.5], "C", 1, Props.StockFinish.WRAPPED)
	_rack_row("EastRack", Vector3(3.2, 0, -3.5), Vector3(2.1, 3.6, 6), -1.0, 3,
		[1.05, 2.25, 3.5], "C", 4, Props.StockFinish.WRAPPED)
	_rack_row("WestReceivingRack", Vector3(-3.2, 0, -8.5), Vector3(2.1, 3.6, 4), 1.0, 2,
		[1.05, 2.25, 3.5], "C", 7, Props.StockFinish.MIXED)
	_rack_row("EastReceivingRack", Vector3(3.2, 0, -8.5), Vector3(2.1, 3.6, 4), -1.0, 2,
		[1.05, 2.25, 3.5], "C", 9, Props.StockFinish.MIXED)
	_rack_row("YardIsland", Vector3(3.2, 0, 4.8), Vector3(2.1, 1.3, 3), -1.0, 2, [1.2])
	Shell.stock_receiving(_dock_equipment)

	# Keep the travel lanes clear between receiving, storage and outbound.
	var paint := Kit.Builder.new()
	for x: float in [-2.0, 2.0]:
		paint.box(Vector3(x, 0.005, -5.5), Vector3(0.06, 0.01, 10.5), PAINT)
	for z: float in [-11.15, 1.85]:
		for x: float in [-7, -5, -3, -1, 1, 3, 5, 7]:
			paint.box(Vector3(x, 0.006, z), Vector3(0.95, 0.01, 0.06), PAINT)
	for x: float in [-9.24, 9.24]:
		paint.stripe(Vector3(x, 0.008, -14.7), Vector3(x, 0.008, 10.6), 0.06, Kit.ENAMEL)
	Shell.traffic_wear(paint)
	paint.build(self, "FloorPaint", false, true)
	# Aisle letter stencilled at the aisle mouth, read when driving towards -Z.
	var aisle := Kit.label("C", 1.1, Kit.IVORY, true, true)
	aisle.name = "AisleStencil"
	aisle.position = Vector3(-1.05, 0.012, -0.2)
	add_child(aisle)


func set_high_bay(active: bool, stock: Array = []) -> void:
	$ReceivingSign.visible = not active
	var points: Array = Contracts.HIGH_BAY.pickups.duplicate()
	for point: Vector3 in stock:
		points[0 if point.x < 0.0 else 1] = point
	if _high_bay != null and (not active or _high_rack_points != points):
		Props.reset(_high_bay, false)
		remove_child(_high_bay)
		_high_bay.queue_free()
		_high_bay = null
	if active and _high_bay == null:
		_high_bay = Node3D.new()
		_high_bay.name = "HighBay"
		add_child(_high_bay)
		_high_rack_points = points
		for i: int in points.size():
			_add_high_bay_rack(points[i], i + 1)
		_add_high_bay_approach()


func _add_high_bay_rack(pickup: Vector3, number: int) -> void:
	# The measured deck is the same surface that carries the contract pallet.
	const HEIGHT := 5.30
	const FOOT := 0.64
	var rack := Props.rack("HighRack%d" % number, Vector3(pickup.x, 0, Contracts.HIGH_BAY_RACK_Z))
	rack.mass = 305.0
	var frame := Kit.Builder.new()
	var half_width := Contracts.HIGH_BAY_BAY_WIDTH * 0.5
	var half_depth := Contracts.HIGH_BAY_BAY_DEPTH * 0.5
	var post_x := half_width - 0.07
	var post_z := half_depth - 0.07
	for x: float in [-post_x, post_x]:
		for z: float in [-post_z, post_z]:
			var upright := Vector3(0.11, HEIGHT - FOOT, 0.11)
			var at := Vector3(x, (HEIGHT + FOOT) * 0.5, z)
			Props.box(rack, upright, at)
			frame.box(at, upright, Kit.INK, Kit.LIGHT)
			var foot := Props.box(rack, Vector3(0.11, FOOT, 0.11), Vector3(x, FOOT * 0.5, z))
			var shoe := Kit.Builder.new()
			shoe.box(Vector3.ZERO, foot.shape.size, Kit.INK, Kit.LIGHT)
			shoe.box(Vector3.DOWN * (FOOT * 0.5 - 0.01), Vector3(0.19, 0.02, 0.18), Kit.STEEL, Kit.LIGHT)
			shoe.box(Vector3(0, -0.12, 0), Vector3(0.123, 0.39, 0.122), Kit.ENAMEL, Kit.LIGHT)
			shoe.build(foot, "Support")
			rack.supports.append(foot)
		for i: int in 4:
			var side := 1.0 if i % 2 == 0 else -1.0
			var a := Vector3(x, 0.71 + 1.1 * i, side * post_z)
			var b := Vector3(x, 1.81 + 1.1 * i, -side * post_z)
			var delta := b - a
			frame.box((a + b) * 0.5, Vector3(0.052, delta.length(), 0.056), Kit.STEEL, Kit.LIGHT,
				Basis(Quaternion(Vector3.UP, delta.normalized())))
	for level: float in [1.75, pickup.y, 4.95]:
		for side: float in [-1.0, 1.0]:
			var at := Vector3(0, level - 0.065, post_z * side)
			var beam := Vector3(post_x * 2.0, 0.13, 0.087)
			Props.box(rack, beam, at)
			frame.box(at, beam, Kit.ENAMEL.lightened(0.09), Kit.LIGHT)
	if pickup.y > 0.0:
		var at := Vector3(0, pickup.y - 0.034, 0)
		var deck := Vector3(post_x * 2.0, 0.068, half_depth * 2.0)
		Props.box(rack, deck, at)
		frame.box(at, deck, Kit.STEEL, Kit.LIGHT)
	var tag_at := Vector3(0, pickup.y - 0.085, post_z + 0.054)
	frame.box(tag_at, Vector3(0.84, 0.16, 0.04), Kit.ENAMEL, 0.004)
	frame.build(rack, "HighBayArt")
	var tag := Kit.label("H%d  ·  %.2f m" % [number, pickup.y], 0.13, Kit.INK_DEEP, false, true, false)
	tag.position = tag_at + Vector3.BACK * 0.024
	rack.add_child(tag)
	Props.place(_high_bay, rack)


func _add_high_bay_approach() -> void:
	var stop := Vector3(0, 0.14, Contracts.HIGH_BAY_STOP_Z)
	box(_high_bay, "WheelStop", stop, Vector3(4.16, 0.28, 0.22), Kit.ENAMEL)
	var paint := Kit.Builder.new()
	for x: float in [-2.02, -0.19, 0.19, 2.02]:
		paint.stripe(Vector3(x, 0.012, -13.08), Vector3(x, 0.012, -11.7), 0.068, Kit.ENAMEL, 0.004)
	for stripe: int in 18:
		var x := -1.98 + stripe * 0.225
		var at := stop + Vector3(x, 0.11, 0.111)
		paint.box(at, Vector3(0.095, 0.083, 0.006), Kit.INK_DEEP, 0.0, Basis(Vector3.FORWARD, PI * 0.23))
	paint.build(_high_bay, "ApproachMarkings", false, true)
	var signage := Kit.Builder.new()
	var sign_at := Vector3(0, 5.57, -10.6)
	for x: float in [-0.50, 0.50]:
		signage.box(sign_at + Vector3(x, 0.23, 0), Vector3(0.035, 0.30, 0.035), Kit.STEEL)
	Kit.wall_sign(_high_bay, signage, "RESERVE STOCK", sign_at,
		Vector2(3.5, 0.44), 0.33)
	signage.build(_high_bay, "ReserveStockSign", false)
	for x: float in Contracts.HIGH_BAY_X:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color("eaf0ff")
		lamp.light_energy = 0.38
		lamp.omni_range = 4.5
		lamp.position = Vector3(x, 5.3, -12.6)
		_high_bay.add_child(lamp)


func reset_props(active: bool, switchback := false) -> void:
	if switchback and _switchback_racks == null:
		_switchback_racks = Node3D.new()
		_switchback_racks.name = "SwitchbackRacks"
		add_child(_switchback_racks)
		_add_switchback_racks()
	elif not switchback and _switchback_racks != null:
		# Clear pending impacts before taking the racks and debris out of the world.
		Props.reset(_switchback_racks, false)
		remove_child(_switchback_racks)
		_switchback_racks.queue_free()
		_switchback_racks = null
	Props.reset(_dock_equipment, active)
	Props.reset(racks, active)
	if _switchback_racks != null:
		Props.reset(_switchback_racks, active)
	if _high_bay != null:
		Props.reset(_high_bay, active)


func wake_props_near(at: Vector3) -> void:
	Props.wake_near(_dock_equipment, at)
	Props.wake_near(racks, at)
	if _switchback_racks != null:
		Props.wake_near(_switchback_racks, at)
	if _high_bay != null:
		Props.wake_near(_high_bay, at)


func sound_props() -> Array[Node]:
	var scenery := racks.get_children()
	scenery.append_array(_dock_equipment.get_children())
	if _switchback_racks != null:
		scenery.append_array(_switchback_racks.get_children())
	if _high_bay != null:
		scenery.append_array(_high_bay.get_children())
	return scenery


func _add_switchback_racks() -> void:
	_rack_row("SouthExtension", Vector3(3.2, 0, 7.35), Vector3(2.1, 2.2, 1.94),
		-1.0, 1, [1.05, 2.1], "", 1, Props.StockFinish.KRAFT, _switchback_racks)


func _rack_row(label: String, centre: Vector3, size: Vector3, aisle: float, bays: int,
		levels: Array[float], letter := "", first_bay := 1, finish := Props.StockFinish.KRAFT,
		parent: Node3D = null) -> void:
	if parent == null:
		parent = racks
	var pitch := size.z / bays
	var segment := Vector3(size.x, size.y, pitch - 0.07)
	var foot_height := 0.72
	for slot: int in bays:
		var at := centre + Vector3(0, 0, -size.z * 0.5 + pitch * (slot + 0.5))
		var rack := Props.rack(label + str(slot + 1), at)
		_rack_shapes(rack, segment, levels, foot_height, aisle if letter != "" else 0.0)
		var art_at := Vector3.UP * segment.y * 0.5
		Pieces.rack_block(rack, "RackArt", art_at, segment, aisle, 1, levels, letter,
			first_bay + slot, slot == bays - 1, foot_height)
		Props.place(parent, rack)
		for side: float in [-1.0, 1.0]:
			var stock := at + Vector3(side * 0.51, 0.002, 0)
			Props.stocked_pallet(parent, stock, PI * 0.5, false, finish)
			for level: float in levels:
				if level == levels.front() or (level < levels.back() and slot % 2 == 0 and side == aisle):
					Props.stocked_pallet(parent, stock + Vector3.UP * (level + 0.045), PI * 0.5, true, finish)


func _rack_shapes(rack: RackFrame, size: Vector3, levels: Array[float], foot_height: float,
		aisle: float) -> void:
	var post := 0.09
	var post_x := (size.x - post) * 0.5
	var post_z := (size.z - post) * 0.5
	for x: float in [-post_x, -0.10, 0.10, post_x]:
		for z: float in [-post_z, post_z]:
			Props.box(rack, Vector3(post, size.y - foot_height, post), Vector3(x, (size.y + foot_height) * 0.5, z))
			var foot := Props.box(rack, Vector3(post, foot_height, post), Vector3(x, foot_height * 0.5, z))
			var art := Kit.Builder.new()
			art.box(Vector3.ZERO, Vector3(post, foot_height, post), Kit.INK, Kit.LIGHT)
			art.box(Vector3.DOWN * (foot_height * 0.5 - 0.01), Vector3(post + 0.07, 0.02, post + 0.07), Kit.STEEL, Kit.LIGHT)
			if is_equal_approx(x, aisle * post_x):
				# Sit just beyond the front of the aisle-side upright guard.
				var face := aisle * (post * 0.5 + 0.011)
				for mark: int in 3:
					art.box(Vector3(face, -0.196 + mark * 0.06, -0.018 + mark * 0.012),
						Vector3(0.002, 0.010, 0.032 + mark * 0.009), Kit.MAST)
			for bolt_x: float in [-0.061, 0.061]:
				art.cylinder(Vector3(bolt_x, 0.025 - foot_height * 0.5, 0), 0.012, 0.014,
					Kit.INK_DEEP, 0.0, Basis.IDENTITY, 6)
			art.build(foot, "Support")
			rack.supports.append(foot)
	for level: float in levels:
		if levels.size() == 1 or level < levels.back():
			Props.box(rack, Vector3(size.x - post, 0.08, size.z - post), Vector3(0, level + 0.005, 0))
		else:
			for side: float in [-1.0, 1.0]:
				Props.box(rack, Vector3(0.06, 0.13, size.z - post), Vector3(side * post_x, level - 0.02, 0))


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
