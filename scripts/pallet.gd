extends RigidBody3D

signal cargo_crushed(pallet: RigidBody3D)

const SIZE := Vector3(1.10, 0.66, 0.90)
const SLOT_TOP := 0.165
const STANDARD_RUNNERS := Vector2(0.12, 0.10)
const NARROW_SLOT_RUNNERS := Vector2(0.18, 0.24)
const MAX_FORK_CORRECTION_SPEED := 0.84
const Kit := preload("res://art/kit/service_kit.gd")
const Timber := preload("res://art/kit/timber.gd")
const Pieces := preload("res://art/kit/pieces.gd")

var tine_contact := false
var tine_truck: RigidBody3D
var contract_stock := false
var steel_stillage := false
var timber_bundle := false
var narrow_slots := false
var damage_speed := 3.2
var cargo_colour := Kit.CARTON
var cargo_damaged := false
var _runners: Array[CollisionShape3D] = []
var _runner_widths := Vector2.ZERO
var _base_art: Node3D
var _cargo_art: Node3D
var _cargo_shape: CollisionShape3D
var _last_fork_position := Vector3.INF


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
	elif timber_bundle:
		Timber.bundle(art, Vector3.UP * (SLOT_TOP + 0.045), Vector2(0.96, 0.81), 0.45)
	else:
		Pieces.cartons(art, Vector3(0, SLOT_TOP + 0.045, 0), Vector2(0.96, 0.81), 0.45, 1, Basis.IDENTITY, Kit.MEDIUM, cargo_colour)
	_cargo_art = art.build(self, "Art")
	set_narrow_slots(narrow_slots)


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
	var prior_truck := tine_truck
	tine_contact = false
	tine_truck = null
	var impact := 0.0
	var fork_support := 0.0
	var has_other_support := false
	for i: int in state.get_contact_count():
		if contract_stock and not cargo_damaged:
			impact += state.get_contact_impulse(i).length()
		var body := state.get_contact_collider_object(i) as RigidBody3D
		if body == null or body.collision_layer != 2:
			has_other_support = has_other_support or state.get_contact_impulse(i).length() > 1.0
			continue
		var shape := state.get_contact_collider_shape(i)
		var owner := body.shape_owner_get_owner(body.shape_find_owner(shape))
		if owner != null and owner.has_meta("fork_tine") and (tine_truck == null or tine_truck == body):
			tine_contact = true
			tine_truck = body
			fork_support += absf(state.get_contact_impulse(i).dot(body.global_basis.y))
	if tine_truck != null and not has_other_support and fork_support > 0.0:
		_follow_sliding_support(state, fork_support, prior_truck == tine_truck)
	else:
		_last_fork_position = Vector3.INF
	if contract_stock and not cargo_damaged and impact > mass * damage_speed:
		cargo_damaged = true
		_show_crushed_cargo.call_deferred()


func _follow_sliding_support(state: PhysicsDirectBodyState3D, support: float, same_truck: bool) -> void:
	var mast := tine_truck.get_node("MastMount")
	if mast.reach_limit <= 0.0:
		_last_fork_position = Vector3.INF
		return
	var surface: Vector3 = mast.reach_surface_velocity
	# The solver follows the truck body but does not see travel of its fork shapes.
	# Carry that movement through loaded contact while the truck is nearly stationary.
	var at := tine_truck.to_local(state.transform.origin)
	var last := _last_fork_position
	_last_fork_position = at
	if (surface.is_zero_approx() or not same_truck or not last.is_finite()
			or tine_truck.linear_velocity.length_squared() > 0.04
			or tine_truck.angular_velocity.length_squared() > 0.04
			or tine_truck.global_basis.y.y < 0.95):
		return
	var axes := tine_truck.global_basis
	var relative := axes.transposed() * (state.linear_velocity - tine_truck.linear_velocity)
	var weight_impulse := maxf(mass * state.total_gravity.length() * state.step, 1.0)
	var travel := surface * state.step
	var slip := at - last - travel
	var grip := MAX_FORK_CORRECTION_SPEED * state.step * clampf(support / weight_impulse, 0.0, 1.0)
	var correction := Vector3(-slip.x, clampf(travel.y - relative.y * state.step, travel.y, 0.0), -slip.z)
	var pose := state.transform
	correction = correction.limit_length(grip)
	pose.origin += axes * correction
	state.transform = pose
	_last_fork_position += correction


func _show_crushed_cargo() -> void:
	_cargo_art.hide()
	_cargo_shape.shape.size = Vector3(0.96, 0.24, 0.81)
	_cargo_shape.position.y = SLOT_TOP + 0.045 + 0.12
	var art := Kit.Builder.new()
	var base := Vector3.UP * (SLOT_TOP + 0.045)
	if timber_bundle:
		Timber.bundle(art, base + Vector3(-0.22, 0, 0.03), Vector2(0.43, 0.72), 0.18)
		Timber.bundle(art, base + Vector3(0.24, 0, -0.03), Vector2(0.43, 0.72), 0.24)
	else:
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
