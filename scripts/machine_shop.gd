extends Node3D

const Kit := preload("res://art/kit/service_kit.gd")
const Props := preload("res://scripts/scenery_props.gd")
const Contracts := preload("res://scripts/contracts.gd")
const EXTRACTOR := Vector3(Contracts.SHOP_X, 0, -7.0)
const GUIDE_X := 0.64

var equipment := Node3D.new()


func _ready() -> void:
	var art := Kit.Builder.new()
	_solid("Slab", Vector3(0, -0.15, 0), Vector3(16, 0.30, 19))
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(16, 0.30, 19)
	floor_mesh.material = Kit.floor_material(Kit.YARD_CONCRETE, 3.0)
	var floor_art := MeshInstance3D.new()
	floor_art.mesh = floor_mesh
	floor_art.position.y = -0.15
	add_child(floor_art)

	for side: float in [-1.0, 1.0]:
		_block(art, "SideWall", Vector3(side * 8.0, 1.85, 0), Vector3(0.25, 3.7, 19), Kit.WALL)
		_block(art, "EndWall", Vector3(0, 1.85, side * 9.5), Vector3(16, 3.7, 0.25), Kit.WALL)
		art.box(Vector3(side * 7.86, 0.45, 0), Vector3(0.03, 0.9, 18.8), Kit.INK)
		art.box(Vector3(0, 0.45, side * 9.36), Vector3(15.8, 0.9, 0.03), Kit.INK)
	_block(art, "Roof", Vector3(0, 3.77, 0), Vector3(16, 0.14, 19), Kit.CONCRETE)
	for z: float in [-7.3, -2.0, 3.3, 8.6]:
		art.box(Vector3(0, 3.48, z), Vector3(15.8, 0.25, 0.16), Kit.STEEL)
		for x: float in [-4, 0, 4]:
			art.box(Vector3(x, 3.32, z), Vector3(1.45, 0.07, 0.20), Kit.IVORY)
	for z: float in [-5.2, 4.0]:
		var light := OmniLight3D.new()
		light.position = Vector3(0, 3.25, z)
		light.omni_range = 11.0
		light.light_energy = 0.48
		add_child(light)
	art.box(Vector3(0, 3.15, -7), Vector3(12, 0.38, 0.55), Kit.STEEL, Kit.MEDIUM)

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
			art.box(Vector3(side * 7.78, 2.46, z), Vector3(0.025, 1.08, 2.46), Color("9ba6a6"))
			for mullion: float in [-0.43, 0.43]:
				art.box(Vector3(side * 7.76, 2.46, z + mullion), Vector3(0.045, 1.13, 0.06), Kit.INK)
		art.box(Vector3(side * 7.79, 1.43, -2.0), Vector3(0.045, 0.048, 10), Kit.STEEL)
		art.box(Vector3(side * 7.76, 1.44, -1.4), Vector3(0.12, 0.20, 0.22), Kit.STEEL, Kit.LIGHT)
	_block(art, "RollerDoor", Vector3(0, 1.45, 9.30), Vector3(3.2, 2.9, 0.15), Kit.STEEL)
	for slat: int in 15:
		art.box(Vector3(0, 0.12 + slat * 0.19, 9.21), Vector3(3.14, 0.027, 0.025), Kit.MAST)
	art.box(Vector3(5.9, 1.04, 9.18), Vector3(1.01, 2.08, 0.08), Kit.INK)
	_label("EXIT", Vector3(5.9, 2.26, 9.12), true)
	_label("OUTBOUND", Vector3(0, 2.98, 9.12), true)
	art.build(self, "ShopFittings")

	equipment.name = "ShopEquipment"
	add_child(equipment)
	Props.roll_cage(equipment, Vector3(-5.5, 0, 2.20), PI * 0.5)
	Props.pallet(equipment, Vector3(5.5, 0, 5.20), 0.12)
	Props.carton(equipment, Vector3(5.4, 0, 2.45), Vector3(0.64, 0.49, 0.58), -0.10, 38.0, true)
	Props.reset(equipment, false)


func _press(art: Kit.Builder, x: float, number: int) -> void:
	_block(art, "Press", Vector3(x, 1.28, -6.55), Vector3(2.6, 2.56, 1.85), Kit.INK)
	art.box(Vector3(x, 1.15, -5.60), Vector3(1.63, 1.31, 0.07), Kit.MAST, Kit.MEDIUM)
	art.box(Vector3(x, 1.51, -5.54), Vector3(1.28, 0.16, 0.08), Kit.STEEL)
	art.box(Vector3(x, 0.85, -5.54), Vector3(1.28, 0.16, 0.08), Kit.STEEL)
	art.box(Vector3(x + 1.02, 1.39, -5.54), Vector3(0.23, 0.36, 0.15), Kit.STEEL)
	art.box(Vector3(x + 1.02, 1.46, -5.45), Vector3(0.14, 0.10, 0.01), Kit.INK_DEEP)
	_label("PRESS %02d" % number, Vector3(x, 2.19, -5.60), false)
	for side: float in [-1.0, 1.0]:
		var guard_x := x + side * GUIDE_X
		_block(art, "MachineGuard", Vector3(guard_x, 0.18, -2.88), Vector3(0.14, 0.36, 2.08), Kit.ENAMEL)
		for z: float in [-3.84, -1.92]:
			art.box(Vector3(guard_x, 0.18, z), Vector3(0.145, 0.36, 0.15), Kit.INK)
		art.box(Vector3(guard_x, 0.011, -0.98), Vector3(0.045, 0.012, 1.60), Kit.ENAMEL)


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
