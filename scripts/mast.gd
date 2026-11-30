extends Marker3D

const MIN_HEIGHT := 0.050
const MAX_HEIGHT := 2.25
const LIFT_SPEED := 0.72
const TILT_SPEED := 0.45
const TILT_FORWARD := -0.17
const TILT_BACK := 0.21
const TINE_SIZE := Vector3(0.11, 0.045, 1.04)
const TINE_SPACING := 0.31
const FIXED_SPACING := Vector2(TINE_SPACING, TINE_SPACING)
const SHIFT_SPEED := 0.24
const SPACING_SPEED := 0.16
const Pallet := preload("res://scripts/pallet.gd")
const Kit := preload("res://art/kit/service_kit.gd")
const CompactArt := preload("res://art/kit/compact_truck.gd")
const CHAIN_X := 0.29
const CHAIN_TOP := 1.60
const CHAIN_ANCHOR := 0.30

@onready var truck = get_parent()
@onready var controls = truck.get_node(truck.controls_path)

var height := MIN_HEIGHT
var max_height := MAX_HEIGHT
var tilt := 0.0
var side_shift := 0.0
var half_spacing := TINE_SPACING
var shift_limit := 0.0
var spacing_limits := FIXED_SPACING
var _rails: Node3D
var _inner_rails: Node3D
var _carriage: Node3D
var _tines: Array[CollisionShape3D] = []
var _backrest: CollisionShape3D
var _chains: Array[Node3D] = []
var _compact_forks: Array[Node3D] = []
var _compact_guard: Node3D
var _compact_carrier: Node3D
var _compact_rails: Array[Node3D] = []


func _ready() -> void:
	_rails = Node3D.new()
	add_child(_rails)
	_inner_rails = Node3D.new()
	_rails.add_child(_inner_rails)
	_carriage = Node3D.new()
	add_child(_carriage)
	var outer := Kit.Builder.new()
	var inner := Kit.Builder.new()
	var carriage := Kit.Builder.new()
	for side: float in [-1.0, 1.0]:
		outer.box(Vector3(side * 0.43, 0.86, -0.02), Vector3(0.09, 1.67, 0.09), Kit.MAST, Kit.HEAVY)
		# Fork height reference on the back of each outer rail.
		outer.box(Vector3(side * 0.43, 0.1, 0.033), Vector3(0.045, 0.12, 0.015), Kit.TIP)
		# Side lift cylinders behind the rails keep the view between the tines clear.
		outer.cylinder(Vector3(side * 0.47, 0.78, 0.06), 0.035, 1.46, Kit.STEEL, Kit.MEDIUM)
		outer.cylinder(Vector3(side * 0.47, 0.06, 0.06), 0.05, 0.08, Kit.MAST, Kit.LIGHT)
		outer.cylinder(Vector3(side * 0.52, 0.55, 0.07), 0.016, 0.95, Kit.HOSE, Kit.LIGHT, Basis.IDENTITY, 6)
		# Tilt cylinders back towards the body.
		outer.cylinder(Vector3(side * 0.40, 0.62, 0.12), 0.03, 0.16, Kit.STEEL, Kit.MEDIUM,
			Basis(Vector3.RIGHT, PI * 0.5), 8)
		inner.box(Vector3(side * 0.35, 0.83, -0.025), Vector3(0.06, 1.60, 0.07), Kit.MAST.lightened(0.18), Kit.HEAVY)
		inner.cylinder(Vector3(side * CHAIN_X, CHAIN_TOP, -0.05), 0.055, 0.05, Kit.STEEL, Kit.MEDIUM,
			Basis(Vector3.FORWARD, PI * 0.5), 12)
		carriage.box(Vector3(side * 0.39, 0.64, -0.055), Vector3(0.06, 1.27, 0.06), Kit.MAST, Kit.HEAVY)
		carriage.box(Vector3(side * CHAIN_X, CHAIN_ANCHOR, -0.05), Vector3(0.06, 0.06, 0.04), Kit.MAST, Kit.MEDIUM)
		var tine := _truck_box(TINE_SIZE)
		tine.set_meta("fork_tine", true)
		_build_tine(tine)
		_tines.append(tine)
	outer.build(_rails, "Art")
	inner.build(_inner_rails, "Art")
	carriage.build(_carriage, "Art")
	for side: float in [-1.0, 1.0]:
		var chain := _chain()
		chain.position = Vector3(side * CHAIN_X, CHAIN_TOP, -0.05)
		_inner_rails.add_child(chain)
		_chains.append(chain)
	_backrest = _truck_box(Vector3(0.88, 0.27, 0.07))
	var plate := Kit.Builder.new()
	plate.box(Vector3.ZERO, Vector3(0.88, 0.27, 0.07), Kit.MAST, Kit.HEAVY)
	for x: float in [-0.3, 0.3]:
		plate.cylinder(Vector3(x, 0.07, 0.036), 0.018, 0.01, Kit.STEEL, 0.0, Basis(Vector3.RIGHT, PI * 0.5), 8)
	plate.build(_backrest, "Art")
	if controls is Control:
		controls.fork_controls = true
	_update_shapes()


func set_compact_art(compact: bool) -> void:
	if compact and _compact_guard == null:
		for tine: CollisionShape3D in _tines:
			_compact_forks.append(CompactArt.fork(TINE_SIZE).build(tine, "CompactArt"))
		var parts := CompactArt.build_mast(_rails, _inner_rails, _carriage)
		_compact_rails = parts.slice(0, 2)
		_compact_guard = parts[2]
		var carrier := Kit.Builder.new()
		carrier.box(Vector3(0, 0.102, -0.043), Vector3(1.00, 0.068, 0.068), Kit.MAST, Kit.MEDIUM)
		_compact_carrier = carrier.build(_backrest, "CompactCarrier")
	if _compact_guard != null:
		_compact_guard.visible = compact
		_compact_carrier.visible = compact
		for part: Node3D in _compact_rails:
			part.visible = compact
		for stage: Node3D in [_rails, _inner_rails, _carriage]:
			stage.get_node("Art").visible = not compact
		for i: int in _tines.size():
			_tines[i].get_node("Art").visible = not compact
			_compact_forks[i].visible = compact


func _build_tine(tine: CollisionShape3D) -> Node3D:
	var blade := Kit.Builder.new()
	blade.box(Vector3.ZERO, TINE_SIZE, Kit.STEEL, Kit.HEAVY)
	blade.box(Vector3(0.0, 0.0, -0.45), Vector3(TINE_SIZE.x + 0.002, TINE_SIZE.y + 0.002, 0.14), Kit.TIP)
	# Shank up the carriage face at the heel.
	blade.box(Vector3(0.0, 0.2, TINE_SIZE.z * 0.5 - 0.015), Vector3(TINE_SIZE.x, 0.40, 0.03), Kit.STEEL, Kit.HEAVY)
	return blade.build(tine, "Art")


func _physics_process(delta: float) -> void:
	var next_tilt := clampf(tilt + controls.tilt * TILT_SPEED * delta, TILT_FORWARD, TILT_BACK)
	var next_height := clampf(height + controls.lift * LIFT_SPEED * delta, MIN_HEIGHT, max_height)
	var next_shift := side_shift
	var next_spacing := half_spacing
	if controls is Control:
		if shift_limit > 0.0:
			next_shift = clampf(side_shift + controls.fork_shift * SHIFT_SPEED * delta, -shift_limit, shift_limit)
		if spacing_limits.x < spacing_limits.y:
			next_spacing = clampf(half_spacing + controls.fork_spread * SPACING_SPEED * delta,
				spacing_limits.x, spacing_limits.y)
	# Keep the tip above level ground while tilting at fork-entry height.
	var ground_clearance := MIN_HEIGHT - minf(0.0, sin(next_tilt) * TINE_SIZE.z)
	next_height = maxf(next_height, ground_clearance)
	if (not is_equal_approx(height, next_height) or not is_equal_approx(tilt, next_tilt)
			or not is_equal_approx(side_shift, next_shift) or not is_equal_approx(half_spacing, next_spacing)):
		height = next_height
		tilt = next_tilt
		side_shift = next_shift
		half_spacing = next_spacing
		_update_shapes()
	if controls is Control:
		var fork_height := global_transform * (_carriage.transform * Vector3(0, TINE_SIZE.y * 0.5, 0))
		var status := "%.2f m  ·  %+.0f°" % [maxf(0.0, fork_height.y), rad_to_deg(tilt)]
		if controls.fork_status != status:
			controls.fork_status = status
			controls.queue_redraw()


func reset() -> void:
	height = MIN_HEIGHT
	tilt = 0.0
	side_shift = 0.0
	half_spacing = clampf(TINE_SPACING, spacing_limits.x, spacing_limits.y)
	_update_shapes()


func configure_attachment(shift: float, spacing: Vector2) -> void:
	shift_limit = shift
	spacing_limits = spacing
	side_shift = 0.0
	half_spacing = clampf(TINE_SPACING, spacing_limits.x, spacing_limits.y)
	_update_shapes()


func pallet_is_clear(pallet: RigidBody3D) -> bool:
	var space := get_world_3d().direct_space_state
	for part: CollisionShape3D in _tines + [_backrest]:
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = part.shape
		query.transform = part.global_transform
		query.collision_mask = 4
		query.margin = 0.025
		for hit: Dictionary in space.intersect_shape(query, 8):
			if hit.collider == pallet:
				return false
	# The tines can be inside an empty slot without touching its walls.
	var to_pallet := pallet.global_transform.affine_inverse()
	for tine in _tines:
		var heel := to_pallet * (tine.global_transform * Vector3(0, 0, TINE_SIZE.z * 0.5))
		var tip := to_pallet * (tine.global_transform * Vector3(0, 0, -TINE_SIZE.z * 0.5))
		var slot_bounds := AABB(
			Vector3(-Pallet.SIZE.x * 0.5, 0.0, -Pallet.SIZE.z * 0.5),
			Vector3(Pallet.SIZE.x, Pallet.SLOT_TOP, Pallet.SIZE.z)).grow(0.04)
		if slot_bounds.intersects_segment(heel, tip) != null:
			return false
	return true


func fork_contacts(pallet: Pallet) -> bool:
	return pallet.tine_truck == truck


func tine_tips() -> PackedVector3Array:
	var tips := PackedVector3Array()
	for tine in _tines:
		tips.append(tine.to_global(Vector3(0, TINE_SIZE.y * 0.5, -TINE_SIZE.z * 0.5)))
	return tips


func _update_shapes() -> void:
	_rails.rotation.x = tilt
	# The inner stage rises once the carriage nears its top, so the chains stay taut.
	_inner_rails.position.y = clampf(height - 0.75, 0.0, 1.6)
	var chain_length := maxf(_inner_rails.position.y + CHAIN_TOP - height - CHAIN_ANCHOR, 0.05)
	for chain in _chains:
		chain.scale.y = chain_length
	var mast_basis := Basis(Vector3.RIGHT, tilt)
	_carriage.transform = Transform3D(mast_basis, mast_basis * Vector3.UP * height)
	var base := transform * _carriage.transform
	for i: int in _tines.size():
		var x := side_shift + (-half_spacing if i == 0 else half_spacing)
		_tines[i].transform = base.translated_local(Vector3(x, 0.0, -TINE_SIZE.z * 0.5))
	_backrest.transform = base.translated_local(Vector3(side_shift, 0.13, 0.005))


func _truck_box(dimensions: Vector3) -> CollisionShape3D:
	var part := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	part.shape = shape
	truck.add_child.call_deferred(part)
	return part


## Lift chain hanging 1 m down from its sheave. _update_shapes stretches it to fit.
func _chain() -> Node3D:
	var links := Kit.Builder.new()
	var count := 26
	for i: int in count:
		var y := -(i + 0.5) / count
		var wide := i % 2 == 0
		links.box(Vector3(0, y, 0), Vector3(0.036 if wide else 0.026, 0.9 / count, 0.012 if wide else 0.02),
			Kit.MAST.lightened(0.2) if wide else Kit.STEEL, Kit.LIGHT * 0.6)
	var holder := Node3D.new()
	holder.name = "Chain"
	links.build(holder, "Art")
	return holder
