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
const MiniArt := preload("res://art/kit/starter_truck.gd")
const CounterArt := preload("res://art/kit/counterbalance_truck.gd")
const StandUpArt := preload("res://art/kit/stand_up_truck.gd")
const ReachArt := preload("res://art/kit/reach_truck.gd")
const REACH_SPEED := 0.34
const REACH_TILT := 0.06
const REACH_LIFT_SPEED := 1.02
const MAX_SWAY := 0.014
const CHAIN_TOP := 1.60
const CHAIN_ANCHOR := 0.30

@onready var truck = get_parent()
@onready var controls = truck.get_node(truck.controls_path)

var height := MIN_HEIGHT
var max_height := MAX_HEIGHT
var tilt_back_limit := TILT_BACK
var tilt := 0.0
var side_shift := 0.0
var half_spacing := TINE_SPACING
var shift_limit := 0.0
var reach_limit := 0.0
var reach_extension := 0.0
var reach_surface_velocity := Vector3.ZERO
var _reach_art: Array[Node3D] = []
var _reach_slide: Node3D
var _reach_rails: Array[CollisionShape3D] = []
var _middle_rails: Node3D
var _last_velocity := Vector3.ZERO
var _sway := 0.0
var _sway_rate := 0.0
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
var _mini_parts: Array[Node3D] = []
var _stand_up_parts: Array[Node3D] = []
var _model_art := {}


func _ready() -> void:
	_rails = Node3D.new()
	add_child(_rails)
	_middle_rails = Node3D.new()
	_rails.add_child(_middle_rails)
	_inner_rails = Node3D.new()
	_middle_rails.add_child(_inner_rails)
	_carriage = Node3D.new()
	add_child(_carriage)
	# The Counterbalance's model parts are the standard art, shown when no other truck's are.
	CounterArt.build_mast(_rails, _inner_rails, _carriage)
	for i: int in 2:
		var tine := _truck_box(TINE_SIZE)
		tine.set_meta("fork_tine", true)
		CounterArt.fork(tine)
		_tines.append(tine)
	for side: float in [-1.0, 1.0]:
		var chain := _chain()
		chain.position = Vector3(side * CounterArt.CHAIN.x, CHAIN_TOP, CounterArt.CHAIN.y)
		_inner_rails.add_child(chain)
		_chains.append(chain)
	_backrest = _truck_box(Vector3(0.88, 0.27, 0.07))
	if controls is Control:
		controls.fork_controls = true
	_update_shapes()


func set_compact_art(compact: bool) -> void:
	if compact and _compact_guard == null:
		for tine: CollisionShape3D in _tines:
			_compact_forks.append(CompactArt.fork(tine))
		var parts := CompactArt.build_mast(_rails, _inner_rails, _carriage)
		_compact_rails = parts.slice(0, 2)
		_compact_guard = parts[2]
		_compact_carrier = CompactArt.carrier(_backrest)
	if _compact_guard != null:
		_compact_guard.visible = compact
		_compact_carrier.visible = compact
		for part: Node3D in _compact_rails + _compact_forks:
			part.visible = compact
	_model_art["compact"] = compact
	_show_standard_art()


## Mini Electric mast, carriage plates and forks. The Mini has no side shift.
func set_mini_art(mini: bool) -> void:
	if mini and _mini_parts.is_empty():
		_mini_parts = MiniArt.build_mast(_rails, _inner_rails, _carriage)
		for tine: CollisionShape3D in _tines:
			_mini_parts.append(MiniArt.fork(tine))
	for part: Node3D in _mini_parts:
		part.visible = mini
	_model_art["mini"] = mini
	_show_standard_art()


func set_stand_up_art(active: bool) -> void:
	if active and _stand_up_parts.is_empty():
		_stand_up_parts = StandUpArt.build_mast(_rails, _inner_rails, _carriage)
	for part: Node3D in _stand_up_parts:
		part.visible = active
	_model_art["stand_up"] = active
	_show_standard_art()


func configure_reach(limit: float) -> void:
	reach_limit = limit
	var active := reach_limit > 0.0
	if active and _reach_art.is_empty():
		_reach_slide = Node3D.new()
		_reach_slide.name = "ReachSlide"
		truck.add_child(_reach_slide)
		ReachArt.reach(_reach_slide)
		_reach_art = ReachArt.build_mast(_rails, _middle_rails, _inner_rails, _carriage)
		_reach_art.append(ReachArt.carrier(_backrest))
		for tine: CollisionShape3D in _tines:
			_reach_art.append(ReachArt.fork(tine))
		for size: Vector3 in [Vector3(0.09, 2.20, 0.12), Vector3(0.075, 2.20, 0.10), Vector3(0.065, 2.22, 0.09)]:
			for side: int in 2:
				_reach_rails.append(_truck_box(size))
	if _reach_slide != null:
		_reach_slide.visible = active
		for part: Node3D in _reach_art:
			part.visible = active
		for collider: CollisionShape3D in _reach_rails:
			collider.disabled = not active
	_model_art["reach"] = active
	_show_standard_art()
	reset()


func _show_standard_art() -> void:
	var standard: bool = not _model_art.values().has(true)
	for stage: Node3D in [_rails, _inner_rails, _carriage]:
		stage.get_node("Art").visible = standard
	for tine: CollisionShape3D in _tines:
		tine.get_node("Art").visible = standard or _model_art.get("stand_up", false)
	var chain_at := CounterArt.CHAIN
	var chain_top := CHAIN_TOP
	if reach_limit > 0.0:
		chain_at = ReachArt.CHAIN
		chain_top = ReachArt.CHAIN_TOP
	elif _model_art.get("mini", false):
		chain_at = MiniArt.CHAIN
	elif _model_art.get("compact", false):
		chain_at = CompactArt.CHAIN
	elif _model_art.get("stand_up", false):
		chain_at = StandUpArt.CHAIN
	for chain: Node3D in _chains:
		chain.position.x = signf(chain.position.x) * chain_at.x
		chain.position.y = chain_top
		chain.position.z = chain_at.y


func _physics_process(delta: float) -> void:
	var has_reach := reach_limit > 0.0
	var next_tilt := clampf(tilt + controls.tilt * TILT_SPEED * delta,
		-REACH_TILT if has_reach else TILT_FORWARD, REACH_TILT if has_reach else tilt_back_limit)
	var lift_speed := REACH_LIFT_SPEED if has_reach else LIFT_SPEED
	var next_height := clampf(height + controls.lift * lift_speed * delta, MIN_HEIGHT, max_height)
	var next_reach := reach_extension
	var sway_changed := false
	if has_reach:
		next_reach = clampf(reach_extension + controls.reach * REACH_SPEED * delta, 0.0, reach_limit)
		sway_changed = _update_sway(delta)
	var previous_support := position + _carriage.position - _carriage.basis.z * TINE_SIZE.z * 0.5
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
			or not is_equal_approx(side_shift, next_shift) or not is_equal_approx(half_spacing, next_spacing)
			or not is_equal_approx(reach_extension, next_reach) or sway_changed):
		height = next_height
		tilt = next_tilt
		side_shift = next_shift
		half_spacing = next_spacing
		reach_extension = next_reach
		_update_shapes()
	var support_at := position + _carriage.position - _carriage.basis.z * TINE_SIZE.z * 0.5
	var slide := (support_at - previous_support) / delta
	reach_surface_velocity = Vector3(0, minf(0.0, slide.y), slide.z) if has_reach else Vector3.ZERO
	if controls is Control:
		var fork_height := global_transform * (_carriage.transform * Vector3(0, TINE_SIZE.y * 0.5, 0))
		var status := "%.2f m  ·  %+.0f°" % [maxf(0.0, fork_height.y), rad_to_deg(tilt)]
		if has_reach:
			status = "%.2f m  ·  %.2f m out" % [maxf(0.0, fork_height.y), reach_extension]
		if controls.fork_status != status:
			controls.fork_status = status
			controls.queue_redraw()


func _update_sway(delta: float) -> bool:
	var velocity: Vector3 = truck.linear_velocity
	var acceleration := (velocity - _last_velocity).dot(truck.global_basis.x) / delta
	_last_velocity = velocity
	var leverage := smoothstep(1.6, max_height, height)
	var target := clampf(acceleration * 0.004, -MAX_SWAY, MAX_SWAY) * leverage
	var prior := _sway
	# A damped lateral bend moves the carriage and tines with the rails.
	_sway_rate += ((target - _sway) * 68.0 - _sway_rate * 7.0) * delta
	_sway = clampf(_sway + _sway_rate * delta, -MAX_SWAY, MAX_SWAY)
	if absf(_sway) < 0.00002 and absf(_sway_rate) < 0.00002:
		_sway = 0.0
		_sway_rate = 0.0
	return not is_equal_approx(prior, _sway)


func reset() -> void:
	reach_extension = 0.0
	reach_surface_velocity = Vector3.ZERO
	_last_velocity = Vector3.ZERO
	_sway = 0.0
	_sway_rate = 0.0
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
	var mast_basis := Basis(Vector3.BACK, _sway) * Basis(Vector3.RIGHT, tilt)
	_rails.basis = mast_basis
	var chain_top := CHAIN_TOP
	if reach_limit > 0.0:
		position.z = ReachArt.MAST.z - reach_extension
		_reach_slide.position = position
		var rise := ReachArt.stage_rise(height)
		_middle_rails.position.y = rise
		_inner_rails.position.y = rise
		chain_top = ReachArt.CHAIN_TOP
		for stage: int in 3:
			var stage_x := [0.365, 0.31, 0.25][stage] as float
			var stage_y := 1.10 + stage * (rise + 0.04) + (0.01 if stage == 2 else 0.0)
			var stage_z := 0.165 if stage == 2 else 0.16
			for side: int in 2:
				_reach_rails[stage * 2 + side].transform = (transform * _rails.transform).translated_local(
					Vector3(stage_x * (side * 2.0 - 1.0), stage_y, stage_z))
	else:
		_middle_rails.position.y = 0.0
		_inner_rails.position.y = clampf(height - 0.75, 0.0, 1.6)
	var chain_length := maxf(
		_middle_rails.position.y + _inner_rails.position.y + chain_top - height - CHAIN_ANCHOR, 0.05)
	for chain in _chains:
		chain.scale.y = chain_length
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
