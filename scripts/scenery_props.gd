extends RefCounted

const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const Breakable := preload("res://scripts/breakable_carton.gd")
const RackFrame := preload("res://scripts/rack_frame.gd")
const LOOSE_LAYER := 16
const CAMERA_LAYER := 32
const COLLISION_MASK := 31
const STOCK_SIZE := Vector3(0.91, 0.0, 0.96)
const SLOT_HEIGHT := 0.14
const DECK_THICKNESS := 0.045
const CENTRE_RUNNER := 0.09
const SIDE_RUNNER := 0.075


static func body(label: String, at: Vector3, kg: float, friction: float, obstructs_camera := false) -> RigidBody3D:
	var prop := RigidBody3D.new()
	_configure(prop, label, at, kg, friction, obstructs_camera)
	return prop


static func _configure(prop: RigidBody3D, label: String, at: Vector3, kg: float, friction: float,
		obstructs_camera: bool) -> void:
	prop.name = label
	prop.position = at
	prop.mass = kg
	prop.collision_layer = LOOSE_LAYER | (CAMERA_LAYER if obstructs_camera else 0)
	prop.collision_mask = COLLISION_MASK
	var material := PhysicsMaterial.new()
	material.friction = friction
	prop.physics_material_override = material
	prop.sleeping = true


static func box(prop: RigidBody3D, dimensions: Vector3, centre: Vector3) -> CollisionShape3D:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collider.shape = shape
	collider.position = centre
	prop.add_child(collider)
	return collider


static func place(parent: Node3D, prop: RigidBody3D) -> void:
	prop.set_meta("spawn_pose", prop.transform)
	parent.add_child(prop, true)


static func reset(parent: Node3D, active: bool) -> void:
	for child: Node in parent.get_children():
		var prop := child as RigidBody3D
		if prop == null:
			continue
		prop.freeze = true
		if prop is Breakable:
			prop.restore()
			prop.collision_layer = LOOSE_LAYER
			prop.collision_mask = COLLISION_MASK
		if prop is RackFrame:
			prop.restore()
		prop.transform = prop.get_meta("spawn_pose")
		prop.linear_velocity = Vector3.ZERO
		prop.angular_velocity = Vector3.ZERO
		prop.reset_physics_interpolation()
		prop.freeze = not active
		prop.sleeping = true


static func wake_near(parent: Node3D, at: Vector3) -> void:
	# A stationary truck can move its fork shapes without waking a sleeping load.
	for child: Node in parent.get_children():
		var prop := child as RigidBody3D
		if prop != null and prop.sleeping and not prop.freeze and prop.global_position.distance_squared_to(at) < 9.0:
			prop.sleeping = false


static func barrier(parent: Node3D, at: Vector3) -> void:
	var block := body("Barrier", at, 285.0, 0.58)
	var art := Kit.Builder.new()
	var foot_height := 0.095
	Pieces.barrier(art, Vector3.UP * foot_height)
	box(block, Vector3(2.0, 0.3, 0.6), Vector3.UP * (foot_height + 0.15))
	box(block, Vector3(2.0, 0.5, 0.26), Vector3.UP * (foot_height + 0.55))
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(side * 0.70, foot_height * 0.5, 0)
		var size := Vector3(0.24, foot_height, 0.60)
		box(block, size, foot)
		art.box(foot, size, Kit.IVORY_DARK, Kit.LIGHT)
	art.build(block, "Barrier")
	place(parent, block)


static func roll_cage(parent: Node3D, at: Vector3, yaw: float) -> void:
	var cart := body("RollCage", at, 104.0, 0.34)
	cart.rotation.y = yaw
	box(cart, Vector3(0.74, 0.14, 0.80), Vector3.UP * 0.15)
	box(cart, Vector3(0.65, 0.71, 0.74), Vector3.UP * 0.565)
	var art := Kit.Builder.new()
	art.box(Vector3.UP * 0.16, Vector3(0.74, 0.10, 0.80), Kit.MAST, Kit.LIGHT)
	for x: float in [-0.34, 0.34]:
		for z: float in [-0.37, 0.37]:
			box(cart, Vector3(0.07, 0.15, 0.15), Vector3(x, 0.075, z))
			art.box(Vector3(x, 0.69, z), Vector3(0.044, 1.04, 0.044), Kit.INK_LIGHT)
			art.cylinder(Vector3(x, 0.075, z), 0.075, 0.07, Kit.TIRE, 0.0,
				Basis(Vector3.FORWARD, PI * 0.5), 8)
		for rung: int in 6:
			art.box(Vector3(x, 0.28 + rung * 0.18, 0), Vector3(0.022, 0.025, 0.74), Kit.STEEL)
		for z: float in [-0.22, 0.0, 0.22]:
			art.box(Vector3(x, 0.70, z), Vector3(0.019, 0.94, 0.019), Kit.STEEL)
	for z: float in [-0.36, 0.36]:
		art.box(Vector3(0, 1.20, z), Vector3(0.70, 0.048, 0.048), Kit.INK)
	Pieces.cartons(art, Vector3.UP * 0.21, Vector2(0.64, 0.73), 0.69, 2)
	art.build(cart, "Cage")
	place(parent, cart)


static func pallet(parent: Node3D, at: Vector3, yaw: float) -> void:
	var prop := body("StockPallet", at, 32.0, 0.48)
	prop.rotation.y = yaw
	prop.continuous_cd = true
	# Jolt needs contact reporting to refresh contacts with the moving tine shapes.
	prop.max_contacts_reported = 24
	box(prop, Vector3(CENTRE_RUNNER, SLOT_HEIGHT, STOCK_SIZE.z), Vector3.UP * SLOT_HEIGHT * 0.5)
	for side: float in [-1.0, 1.0]:
		var x := side * (STOCK_SIZE.x - SIDE_RUNNER) * 0.5
		box(prop, Vector3(SIDE_RUNNER, SLOT_HEIGHT, STOCK_SIZE.z), Vector3(x, SLOT_HEIGHT * 0.5, 0))
	box(prop, Vector3(STOCK_SIZE.x, DECK_THICKNESS, STOCK_SIZE.z), Vector3.UP * (SLOT_HEIGHT + DECK_THICKNESS * 0.5))
	var art := Kit.Builder.new()
	Pieces.pallet(art, Vector3.ZERO, STOCK_SIZE, SLOT_HEIGHT, Basis.IDENTITY, 0.0, CENTRE_RUNNER, SIDE_RUNNER)
	art.build(prop, "Pallet")
	place(parent, prop)


static func stocked_pallet(parent: Node3D, at: Vector3, yaw: float, split: bool) -> void:
	pallet(parent, at, yaw)
	var turn := Basis(Vector3.UP, yaw)
	var on_deck := at + Vector3.UP * (SLOT_HEIGHT + DECK_THICKNESS + 0.002)
	if split:
		for side: float in [-1.0, 1.0]:
			carton(parent, on_deck + turn * Vector3(side * 0.208, 0, 0),
				Vector3(0.397, 0.48, 0.86), yaw, 56.0, true)
	else:
		carton(parent, on_deck, Vector3(0.814, 0.54, 0.86), yaw, 108.0)


static func carton(parent: Node3D, at: Vector3, size: Vector3, yaw: float, kg: float, breakable := false) -> void:
	var prop: RigidBody3D = Breakable.new() if breakable else RigidBody3D.new()
	_configure(prop, "StockCarton", at, kg, 0.45, false)
	prop.rotation.y = yaw
	_carton_art(prop, size, Kit.CARTON)
	if prop is Breakable:
		prop.impact_break.connect(_scatter.bind(size))
	place(parent, prop)


static func _carton_art(prop: RigidBody3D, size: Vector3, colour: Color) -> void:
	var art := Kit.Builder.new()
	art.box(Vector3.UP * size.y * 0.5, size, colour, Kit.LIGHT)
	art.box(Vector3.UP * (size.y + 0.002), Vector3(0.06, 0.004, size.z), Kit.TAPE)
	art.box(Vector3(0, size.y - 0.055, size.z * 0.5 + 0.002), Vector3(0.06, 0.11, 0.004), Kit.TAPE)
	art.build(prop, "Carton")
	box(prop, size, Vector3.UP * size.y * 0.5)


static func _scatter(prop: Breakable, size: Vector3) -> void:
	var part_size := Vector3(size.x, size.y * 0.48, size.z)
	var original := prop.global_transform
	var velocity := prop.linear_velocity
	var spin := prop.angular_velocity
	for part: int in 2:
		var offset := original.basis.y * (size.y * part * 0.51)
		var piece := body("CartonPiece", Vector3.ZERO, prop.mass * 0.5, 0.42)
		piece.top_level = true
		_carton_art(piece, part_size, Kit.CARTON.darkened(0.06 * part))
		prop.add_child(piece, true)
		piece.global_transform = Transform3D(original.basis, original.origin + offset)
		piece.linear_velocity = velocity + spin.cross(offset)
		piece.angular_velocity = spin
		piece.sleeping = false
		prop.fragments.append(piece)



static func rack(label: String, at: Vector3) -> RackFrame:
	var prop := RackFrame.new()
	_configure(prop, label, at, 150.0, RackFrame.UPRIGHT_FRICTION, true)
	prop.physics_material_override.rough = true
	prop.continuous_cd = true
	prop.supports_broken.connect(_scatter_feet)
	return prop


static func _scatter_feet(frame: RackFrame, feet: Array[CollisionShape3D], direction: Vector3) -> void:
	for foot: CollisionShape3D in feet:
		var size: Vector3 = foot.shape.size
		var piece := body("RackFoot", Vector3.ZERO, 3.5, 0.70)
		piece.top_level = true
		box(piece, size, Vector3.ZERO)
		var art := Kit.Builder.new()
		art.box(Vector3.ZERO, size, Kit.INK, Kit.LIGHT)
		art.box(Vector3.DOWN * (size.y * 0.5 - 0.01), Vector3(0.14, 0.02, 0.14), Kit.INK_DEEP)
		art.build(piece, "Support")
		frame.add_child(piece, true)
		# Clear the broken joint so the detached post cannot prop up the frame.
		piece.global_transform = foot.global_transform.translated(direction * (size.x + 0.05))
		piece.linear_velocity = frame.linear_velocity + frame.angular_velocity.cross(foot.global_position - frame.global_position)
		piece.angular_velocity = frame.angular_velocity
		piece.sleeping = false
		piece.apply_impulse(direction * piece.mass * 0.6, Vector3.UP * size.y * 0.4)
		frame.fragments.append(piece)
