extends Node3D

const Kit := preload("res://art/kit/service_kit.gd")
const Props := preload("res://scripts/scenery_props.gd")
const Contracts := preload("res://scripts/contracts.gd")
const EXTRACTOR := Vector3(Contracts.SHOP_X, 0, -7.0)
const GUIDE_X := 0.64
const SHOP_WALL := Color("b9bebc")
const SHOP_FLOOR := Color("9e9e96")
const GALVANISED := Color("a8b0b3")
const CAST_GREEN := Color("526766")
const GLASS := Color("829ba7")
const NEUTRAL_LIGHT := Color("e4edf6")
const TASK_LIGHT := Color("ffddad")
const BARE_METAL := Color("888880")

var equipment := Node3D.new()


func _ready() -> void:
	var art := Kit.Builder.new()
	_solid("Slab", Vector3(0, -0.15, 0), Vector3(16, 0.30, 19))
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(16, 0.30, 19)
	floor_mesh.material = Kit.floor_material(SHOP_FLOOR, 3.0)
	var floor_art := MeshInstance3D.new()
	floor_art.mesh = floor_mesh
	floor_art.position.y = -0.15
	floor_art.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_art)

	for side: float in [-1.0, 1.0]:
		_block(art, "SideWall", Vector3(side * 8.0, 1.85, 0), Vector3(0.25, 3.7, 19), SHOP_WALL)
		_block(art, "EndWall", Vector3(0, 1.85, side * 9.5), Vector3(16, 3.7, 0.25), SHOP_WALL)
		art.box(Vector3(side * 7.86, 0.45, 0), Vector3(0.03, 0.9, 18.8), Kit.INK)
		art.box(Vector3(0, 0.45, side * 9.36), Vector3(15.8, 0.9, 0.03), Kit.INK)
	_block(art, "Roof", Vector3(0, 3.77, 0), Vector3(16, 0.14, 19), Kit.CONCRETE)
	_build_services(art)

	for lane: int in Contracts.SHOP_LANES.size():
		var x: float = Contracts.SHOP_LANES[lane]
		_press(art, x, lane + 1)
	for x: float in [-5.6, 5.6]:
		var side := signf(x)
		_block(art, "WorkBench", Vector3(x, 0.90, -0.8), Vector3(1.75, 0.12, 4.0), Kit.STEEL)
		_block(art, "Cabinet", Vector3(x, 0.43, -1.9), Vector3(1.50, 0.86, 1.65), Kit.INK_LIGHT)
		for y: float in [0.19, 0.39, 0.59]:
			art.box(Vector3(x - side * 0.76, y, -1.9), Vector3(0.04, 0.18, 1.58), Kit.INK, Kit.LIGHT)
			art.box(Vector3(x - side * 0.80, y + 0.02, -1.9), Vector3(0.035, 0.04, 0.43), Kit.STEEL)
		for z: float in [-2.6, 0.9]:
			_block(art, "BenchLeg", Vector3(x, 0.43, z), Vector3(1.2, 0.86, 0.12), Kit.MAST)
		for z: float in [-1.7, -0.8, 0.1]:
			art.box(Vector3(x, 1.06, z), Vector3(0.6, 0.19, 0.48), Kit.INK_LIGHT, Kit.LIGHT)
			art.box(Vector3(x, 1.16, z), Vector3(0.47, 0.017, 0.36), Kit.MAST)
		for z: float in [-5.5, -2.4, 0.7]:
			art.box(Vector3(side * 7.83, 2.46, z), Vector3(0.075, 1.21, 2.6), Kit.INK, Kit.LIGHT)
			art.box(Vector3(side * 7.78, 2.46, z), Vector3(0.025, 1.08, 2.46), GLASS)
			for mullion: float in [-0.43, 0.43]:
				art.box(Vector3(side * 7.76, 2.46, z + mullion), Vector3(0.045, 1.13, 0.06), Kit.INK)
		art.box(Vector3(side * 7.79, 1.43, -2.0), Vector3(0.045, 0.048, 10), Kit.STEEL)
		art.box(Vector3(side * 7.76, 1.44, -1.4), Vector3(0.12, 0.20, 0.22), Kit.STEEL, Kit.LIGHT)
		_bench_detail(art, x)
	_block(art, "RollerDoor", Vector3(0, 1.45, 9.30), Vector3(3.2, 2.9, 0.15), Kit.STEEL)
	for slat: int in 15:
		art.box(Vector3(0, 0.12 + slat * 0.19, 9.21), Vector3(3.14, 0.027, 0.025), Kit.MAST)
	art.box(Vector3(5.9, 1.04, 9.18), Vector3(1.01, 2.08, 0.08), Kit.INK)
	_label("EXIT", Vector3(5.9, 2.26, 9.12), true)
	_label("OUTBOUND", Vector3(0, 2.98, 9.12), true)
	art.box(Vector3(0, 2.73, -9.353), Vector3(4.7, 0.40, 0.027), Kit.INK, Kit.LIGHT)
	_label("ALDER MACHINE WORKS", Vector3(0, 2.73, -9.329), false)
	art.build(self, "ShopFittings")
	_build_floor_marks()

	equipment.name = "ShopEquipment"
	add_child(equipment)
	Props.roll_cage(equipment, Vector3(-5.5, 0, 2.20), PI * 0.5)
	_tool_cart(Vector3(5.6, 0, 5.15))
	Props.carton(equipment, Vector3(5.4, 0, 2.45), Vector3(0.64, 0.49, 0.58), -0.10, 38.0, true)
	Props.reset(equipment, false)


func _build_services(art: Kit.Builder) -> void:
	for z: float in [-7.3, -2.0, 3.3, 8.6]:
		art.box(Vector3(0, 3.46, z), Vector3(15.74, 0.28, 0.13), Kit.MAST)
		art.box(Vector3(0, 3.33, z), Vector3(15.74, 0.036, 0.24), Kit.STEEL)
		for side: float in [-1, 1]:
			var x := side * 7.81
			_block(art, "Column", Vector3(x, 1.72, z), Vector3(0.15, 3.44, 0.22), Kit.STEEL)
		for x: float in [-4, 0, 4]:
			art.box(Vector3(x, 3.255, z), Vector3(1.68, 0.11, 0.27), Kit.MAST, Kit.LIGHT)
			art.box(Vector3(x, 3.193, z), Vector3(1.54, 0.02, 0.21), Kit.IVORY)
	for z: float in [-5.2, 4.0]:
		var light := OmniLight3D.new()
		light.position = Vector3(0, 3.21, z)
		light.light_color = NEUTRAL_LIGHT
		light.omni_range = 10.0
		light.light_energy = 0.56
		add_child(light)

	var horizontal := Basis(Vector3.FORWARD, PI * 0.5)
	art.cylinder(Vector3(0, 3.17, -7.25), 0.26, 13.9, GALVANISED, 0, horizontal)
	for x: float in [-6.0, -3.0, 0, 3.0, 6.0]:
		art.cylinder(Vector3(x, 3.17, -7.25), 0.273, 0.04, Kit.STEEL, 0, horizontal)
		art.box(Vector3(x, 3.55, -7.25), Vector3(0.045, 0.27, 0.045), Kit.MAST)


func _press(art: Kit.Builder, x: float, number: int) -> void:
	# The open throat is bounded by the same parts that form the press collision.
	_block(art, "PressBase", Vector3(x, 0.36, -6.55), Vector3(2.6, 0.72, 1.85), CAST_GREEN)
	_block(art, "PressBack", Vector3(x, 1.36, -7.08), Vector3(2.6, 1.28, 0.79), Kit.MAST)
	_block(art, "PressCrown", Vector3(x, 2.28, -6.55), Vector3(2.6, 0.56, 1.85), CAST_GREEN)
	for side: float in [-1, 1]:
		_block(art, "PressColumn", Vector3(x + side * 1.06, 1.36, -6.15),
			Vector3(0.48, 1.28, 1.05), CAST_GREEN)
		var rod := Vector3(x + side * 0.68, 1.43, -6.11)
		art.cylinder(rod, 0.042, 1.32, GALVANISED)
		art.cylinder(rod + Vector3.UP * 0.53, 0.061, 0.18, Kit.MAST)
		_solid("PressGuideRod", rod, Vector3(0.08, 1.32, 0.08))
		var panel := Vector3(x + side * 1.06, 1.21, -5.618)
		art.box(panel, Vector3(0.33, 0.54, 0.017), Kit.ENAMEL, Kit.LIGHT)
		art.box(panel + Vector3.BACK * 0.01, Vector3(0.27, 0.47, 0.014), Kit.MAST)
		for row: int in 7:
			art.box(panel + Vector3(0, -0.18 + row * 0.06, 0.019), Vector3(0.25, 0.018, 0.012), Kit.STEEL)
	art.cylinder(Vector3(x, 1.83, -6.11), 0.17, 0.35, Kit.MAST)
	art.cylinder(Vector3(x, 1.60, -6.11), 0.092, 0.23, GALVANISED)
	_block(art, "MovingPlaten", Vector3(x, 1.45, -6.11), Vector3(1.34, 0.13, 0.69), Kit.STEEL)
	_block(art, "DieBed", Vector3(x, 0.79, -6.14), Vector3(1.61, 0.14, 0.95), Kit.MAST)
	for slot: float in [-0.48, -0.24, 0, 0.24, 0.48]:
		art.box(Vector3(x + slot, 0.861, -6.14), Vector3(0.015, 0.008, 0.91), Kit.INK_DEEP)
	Kit.wall_sign(self, art, "PRESS %02d" % number, Vector3(x, 2.32, -5.625), Vector2(1.49, 0.30), 0.21)

	# The control station and its cable stay behind the stand and guide ends.
	var control_x := x + (1.05 if number == 2 else -1.05)
	_block(art, "Control", Vector3(control_x, 1.49, -5.60), Vector3(0.26, 0.37, 0.15), Kit.MAST)
	art.box(Vector3(control_x, 1.55, -5.52), Vector3(0.17, 0.09, 0.015), GLASS, Kit.LIGHT)
	var face := Basis(Vector3.RIGHT, PI * 0.5)
	art.cylinder(Vector3(control_x, 1.42, -5.518), 0.035, 0.019, Kit.TIP, 0, face)
	art.cylinder(Vector3(control_x - 0.06, 1.42, -5.518), 0.018, 0.012, Kit.ENAMEL, 0, face)
	art.cylinder(Vector3(control_x, 1.16, -5.579), 0.018, 0.35, Kit.HOSE)
	art.cylinder(Vector3(x, 2.77, -7.25), 0.17, 0.46, GALVANISED)
	art.cylinder(Vector3(x, 3.0, -7.25), 0.19, 0.06, Kit.STEEL)

	art.box(Vector3(x, 2.062, -5.52), Vector3(0.65, 0.09, 0.19), Kit.MAST, Kit.LIGHT)
	art.box(Vector3(x, 2.007, -5.52), Vector3(0.54, 0.017, 0.125), Kit.IVORY)
	var task := SpotLight3D.new()
	task.position = Vector3(x, 1.99, -5.44)
	task.rotation.x = deg_to_rad(-56.0)
	task.light_color = TASK_LIGHT
	task.light_energy = 1.22
	task.spot_range = 5.0
	task.spot_angle = 41.0
	add_child(task)
	_press_wear(art, x, number)

	for side: float in [-1.0, 1.0]:
		_guide(art, x + side * GUIDE_X, side)


func _press_wear(art: Kit.Builder, x: float, number: int) -> void:
	for side: float in [-1.0, 1.0]:
		for mark: int in 4:
			var at := Vector3(x + side * (0.62 + mark * 0.14), 0.15 + mark * 0.094, -5.619)
			art.box(at, Vector3(0.084 - mark * 0.012, 0.016, 0.006), BARE_METAL, 0,
				Basis(Vector3.BACK, side * (0.18 + mark * 0.13)))
		for z: float in [-6.49, -6.25, -6.01, -5.82]:
			art.box(Vector3(x + side * 0.763, 0.864, z), Vector3(0.048, 0.009, 0.16), GALVANISED)
		var grease := Vector3(x + side * 0.68, 1.025, -6.11)
		art.cylinder(grease, 0.046, 0.11, Kit.HOSE)
	var badge := Vector3(x + (0.89 if number == 1 else -0.89), 0.56, -5.615)
	art.box(badge, Vector3(0.34, 0.14, 0.018), Kit.STEEL, Kit.LIGHT)
	for line: int in 3:
		art.box(badge + Vector3(0, (line - 1) * 0.031, 0.012), Vector3(0.25, 0.012, 0.006), Kit.MAST)


func _guide(art: Kit.Builder, x: float, side: float) -> void:
	_block(art, "MachineGuard", Vector3(x, 0.18, -2.88), Vector3(0.14, 0.36, 2.08), Kit.ENAMEL)
	for z: float in [-3.81, -2.89, -1.95]:
		art.box(Vector3(x, 0.024, z), Vector3(0.132, 0.044, 0.19), Kit.MAST, Kit.LIGHT)
		art.cylinder(Vector3(x, 0.357, z), 0.024, 0.006, Kit.STEEL, 0, Basis.IDENTITY, 6)
	art.box(Vector3(x - side * 0.067, 0.24, -2.90), Vector3(0.006, 0.052, 1.72), GALVANISED)
	var end := Basis(Vector3.FORWARD, deg_to_rad(36.0))
	for y: float in [0.09, 0.20, 0.31]:
		art.box(Vector3(x, y, -1.839), Vector3(0.107, 0.038, 0.005), Kit.INK_DEEP, 0.0, end)


func _bench_detail(art: Kit.Builder, x: float) -> void:
	var facing := signf(x)
	var at := Vector3(x, 0.96, 0.70)
	art.box(at + Vector3.UP * 0.06, Vector3(0.28, 0.12, 0.32), CAST_GREEN, Kit.MEDIUM)
	for z: float in [-0.15, 0.15]:
		art.box(at + Vector3(0, 0.15, z), Vector3(0.26, 0.08, 0.06), GALVANISED, Kit.LIGHT)
	art.cylinder(at + Vector3(0, 0.09, 0.23), 0.018, 0.32, Kit.STEEL, 0,
		Basis(Vector3.FORWARD, PI * 0.5))
	var board := Vector3(x + facing * 0.77, 1.43, -0.8)
	art.box(board, Vector3(0.08, 0.73, 3.76), Kit.MAST, Kit.LIGHT)
	for i: int in 7:
		var handle := board + Vector3(-facing * 0.051, 0.13, -1.58 + 0.28 * i)
		var length := 0.19 + 0.027 * (i % 3)
		art.box(handle - Vector3.UP * length * 0.5, Vector3(0.036, length, 0.037), GALVANISED, Kit.LIGHT)
		art.cylinder(handle, 0.042, 0.037, Kit.STEEL, 0, Basis(Vector3.FORWARD, PI * 0.5), 10)


func _build_floor_marks() -> void:
	var art := Kit.Builder.new()
	# Brighter lead-in marks separate the floor routes from the steel guard faces.
	for x: float in Contracts.SHOP_LANES:
		for smear: int in 4:
			var at := Vector3(x - 0.86 + 0.48 * smear, 0.007, -5.41 + 0.12 * (smear % 2))
			art.box(at, Vector3(0.39, 0.004, 0.24), SHOP_FLOOR.darkened(0.20), 0,
				Basis(Vector3.UP, 0.32 + smear * 0.19))
		for side: float in [-1.0, 1.0]:
			var line_x := x + side * GUIDE_X
			art.stripe(Vector3(line_x, 0.011, -1.82), Vector3(line_x, 0.011, -0.55), 0.045, Kit.ENAMEL)
			art.box(Vector3(line_x, 0.006, -2.88), Vector3(0.22, 0.009, 2.20), Kit.CONCRETE.darkened(0.23))
			for z: float in [-0.15, 0.75]:
				var scuff := Vector3(x + side * 0.43, 0.006, z)
				art.stripe(scuff, scuff + Vector3(-side * 0.034, 0, 0.58), 0.065, SHOP_FLOOR.darkened(0.11))
	for side: float in [-1.0, 1.0]:
		var x := side * 4.39
		for z: float in [-1.9, -0.65, 0.60, 1.85, 3.1]:
			art.stripe(Vector3(x, 0.010, z), Vector3(x, 0.010, z + 0.68), 0.045, Kit.IVORY_DARK)
	art.build(self, "ShopFloorMarks", false, true)


func build_pickup_stand(parent: Node3D, centre: Vector3, size: Vector3) -> void:
	var stand := StaticBody3D.new()
	stand.name = "PalletStand"
	stand.position = centre
	stand.collision_layer = 1 | Props.CAMERA_LAYER
	stand.collision_mask = 0
	stand.set_meta("steel_contact", true)
	parent.add_child(stand, true)
	var art := Kit.Builder.new()
	var half := size * 0.5
	const DECK := 0.062
	_stand_piece(stand, art, Vector3(0, half.y - DECK * 0.5, 0),
		Vector3(size.x, DECK, size.z), GALVANISED)
	for x: float in [-1, 1]:
		for z: float in [-1, 1]:
			var foot := Vector3(x * (half.x - 0.080), -half.y + 0.023, z * (half.z - 0.080))
			_stand_piece(stand, art, foot, Vector3(0.16, 0.046, 0.16), Kit.MAST)
			const FOOT_HEIGHT := 0.046
			var leg := Vector3(foot.x, (FOOT_HEIGHT - DECK) * 0.5, foot.z)
			_stand_piece(stand, art, leg, Vector3(0.09, size.y - FOOT_HEIGHT - DECK, 0.09), CAST_GREEN)
	for z: float in [-1, 1]:
		_stand_piece(stand, art, Vector3(0, half.y - DECK - 0.048, z * (half.z - 0.08)),
			Vector3(size.x - 0.13, 0.096, 0.081), CAST_GREEN)
	art.box(Vector3(0, half.y - DECK * 0.5, half.z + 0.002), Vector3(0.75, 0.026, 0.006), Kit.ENAMEL)
	for x: float in [-0.47, 0.47]:
		art.box(Vector3(x, half.y + 0.001, 0), Vector3(0.042, 0.002, size.z * 0.91), Kit.STEEL)
	art.build(stand, "StandArt")


func _stand_piece(stand: StaticBody3D, art: Kit.Builder, at: Vector3, size: Vector3, colour: Color) -> void:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	collider.position = at
	stand.add_child(collider)
	art.box(at, size, colour, Kit.LIGHT)


func _tool_cart(at: Vector3) -> void:
	var cart := Props.body("ToolCart", at, 68.0, 0.62, true)
	var art := Kit.Builder.new()
	Props.box(cart, Vector3(0.57, 0.55, 0.88), Vector3(0, 0.40, 0))
	art.box(Vector3(0, 0.40, 0), Vector3(0.57, 0.55, 0.88), CAST_GREEN, Kit.MEDIUM)
	Props.box(cart, Vector3(0.58, 0.06, 0.89), Vector3(0, 0.69, 0))
	art.box(Vector3(0, 0.69, 0), Vector3(0.58, 0.06, 0.89), Kit.MAST, Kit.LIGHT)
	for y: float in [0.26, 0.41, 0.56]:
		art.box(Vector3(-0.285, y, 0), Vector3(0.017, 0.126, 0.80), CAST_GREEN.darkened(0.17), Kit.LIGHT)
		art.box(Vector3(-0.298, y + 0.035, 0), Vector3(0.024, 0.026, 0.45), GALVANISED, Kit.LIGHT)
	for x: float in [-0.22, 0.22]:
		for z: float in [-0.35, 0.35]:
			var wheel := Vector3(x, 0.062, z)
			Props.box(cart, Vector3(0.054, 0.124, 0.124), wheel)
			art.cylinder(wheel, 0.062, 0.054, Kit.TIRE, 0, Basis(Vector3.FORWARD, PI * 0.5), 10)
	art.build(cart, "ToolCartArt")
	Props.place(equipment, cart)


func _label(caption: String, at: Vector3, face_in: bool) -> void:
	var sign := Kit.label(caption, 0.24, Kit.IVORY if not face_in else Kit.INK, false, true)
	sign.position = at
	sign.rotation.y = PI if face_in else 0.0
	add_child(sign)


func _block(art: Kit.Builder, title: String, at: Vector3, size: Vector3, colour: Color) -> void:
	_solid(title, at, size)
	art.box(at, size, colour, Kit.LIGHT)


func _solid(title: String, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = title
	body.collision_layer = 1 | Props.CAMERA_LAYER
	body.collision_mask = 0
	body.position = at
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	add_child(body, true)
