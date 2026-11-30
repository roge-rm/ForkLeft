extends RigidBody3D

signal cargo_crushed(pallet: RigidBody3D)

const SIZE := Vector3(1.10, 0.66, 0.90)
const SLOT_TOP := 0.165
const STANDARD_RUNNERS := Vector2(0.12, 0.10)
const NARROW_SLOT_RUNNERS := Vector2(0.18, 0.24)
const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")

var tine_contact := false
var tine_truck: RigidBody3D
var contract_stock := false
var steel_stillage := false
var cargo_colour := Kit.CARTON
var cargo_damaged := false
var _runners: Array[CollisionShape3D] = []
var _runner_widths := Vector2.ZERO
var _base_art: Node3D
var _cargo_art: Node3D
var _cargo_shape: CollisionShape3D


func _ready() -> void:
	for i: int in 3:
		_runners.append(_box(Vector3(0.10, SLOT_TOP, SIZE.z), Vector3.UP * SLOT_TOP * 0.5))
	_box(Vector3(SIZE.x, 0.045, SIZE.z), Vector3(0, SLOT_TOP + 0.0225, 0))
	_cargo_shape = _box(Vector3(0.96, 0.45, 0.81), Vector3(0, 0.435, 0))
	var art := Kit.Builder.new()
	if steel_stillage:
		var bottom := SLOT_TOP + 0.045
		art.box(Vector3(0, bottom + 0.17, 0), Vector3(0.96, 0.34, 0.81), cargo_colour, Kit.MEDIUM)
		for x: float in [-0.45, 0.45]:
			for z: float in [-0.38, 0.38]:
				art.box(Vector3(x, bottom + 0.225, z), Vector3(0.06, 0.45, 0.06), Kit.MAST, Kit.LIGHT)
				art.box(Vector3(x, bottom + 0.43, z), Vector3(0.11, 0.04, 0.11), Kit.STEEL)
		for z: float in [-0.405, 0.405]:
			art.box(Vector3(0, bottom + 0.29, z), Vector3(0.92, 0.045, 0.022), Kit.STEEL)
			art.box(Vector3(0, bottom + 0.225, z), Vector3(0.26, 0.22, 0.024), Kit.MAST)
		for x: float in [-0.29, 0.0, 0.29]:
			art.cylinder(Vector3(x, bottom + 0.37, 0), 0.105, 0.085, Kit.STEEL)
	else:
		Pieces.cartons(art, Vector3(0, SLOT_TOP + 0.045, 0), Vector2(0.96, 0.81), 0.45, 1, Basis.IDENTITY, Kit.MEDIUM, cargo_colour)
	_cargo_art = art.build(self, "Art")
	set_narrow_slots(steel_stillage)


func set_narrow_slots(narrow: bool) -> void:
	var widths := NARROW_SLOT_RUNNERS if narrow else STANDARD_RUNNERS
	if widths == _runner_widths:
		return
	_runner_widths = widths
	_runners[0].shape.size.x = widths.x
	for i: int in [1, 2]:
		_runners[i].shape.size.x = widths.y
		_runners[i].position.x = (2 * i - 3) * (SIZE.x - widths.y) * 0.5
	if _base_art != null:
		remove_child(_base_art)
		_base_art.queue_free()
	var art := Kit.Builder.new()
	if steel_stillage:
		for runner: CollisionShape3D in _runners:
			art.box(runner.position, runner.shape.size, Kit.MAST, Kit.LIGHT)
		art.box(Vector3(0, SLOT_TOP + 0.0225, 0), Vector3(SIZE.x, 0.045, SIZE.z), Kit.STEEL, Kit.LIGHT)
	else:
		Pieces.pallet(art, Vector3.ZERO, SIZE, SLOT_TOP, Basis.IDENTITY, Kit.LIGHT, widths.x, widths.y)
	_base_art = art.build(self, "PalletBase")


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	tine_contact = false
	tine_truck = null
	var impact := 0.0
	for i: int in state.get_contact_count():
		if contract_stock and not cargo_damaged:
			impact += state.get_contact_impulse(i).length()
		if tine_contact:
			continue
		var body := state.get_contact_collider_object(i) as RigidBody3D
		if body == null or body.collision_layer != 2:
			continue
		var shape := state.get_contact_collider_shape(i)
		var owner := body.shape_owner_get_owner(body.shape_find_owner(shape))
		if owner != null and owner.has_meta("fork_tine"):
			tine_contact = true
			tine_truck = body
	if contract_stock and not cargo_damaged and impact > mass * 3.2:
		cargo_damaged = true
		_show_crushed_cargo.call_deferred()


func _show_crushed_cargo() -> void:
	_cargo_art.hide()
	_cargo_shape.shape.size = Vector3(0.96, 0.24, 0.81)
	_cargo_shape.position.y = SLOT_TOP + 0.045 + 0.12
	var art := Kit.Builder.new()
	var base := Vector3.UP * (SLOT_TOP + 0.045)
	art.box(base + Vector3(-0.23, 0.085, -0.02), Vector3(0.43, 0.17, 0.74), cargo_colour.darkened(0.18))
	art.box(base + Vector3(0.24, 0.11, 0.02), Vector3(0.40, 0.22, 0.73), Kit.MAST if steel_stillage else Kit.CARTON)
	art.box(base + Vector3(0.24, 0.224, 0.02), Vector3(0.05, 0.008, 0.70), Kit.STEEL if steel_stillage else Kit.TAPE)
	art.build(self, "CrushedCargo")
	cargo_crushed.emit(self)


func _box(dimensions: Vector3, centre: Vector3) -> CollisionShape3D:
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collision.shape = shape
	collision.position = centre
	add_child(collision)
	return collision
