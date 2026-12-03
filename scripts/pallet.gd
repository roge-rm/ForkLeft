extends RigidBody3D

signal cargo_crushed(pallet: RigidBody3D)

const SIZE := Vector3(1.10, 0.66, 0.90)
const CONTAINER_SIZE := Vector3(6.06, 2.59, 2.44)
const CONTAINER_CORNERS := Vector2(2.93, 1.10)
const INDUSTRIAL := ["casting", "machine_skid", "coil"]
const INDUSTRIAL_DECK := Vector2(1.72, 1.65)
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
var cargo_kind := ""
var cargo_colour := Kit.CARTON
var cargo_damaged := false
var container_locked := false
var load_centre := 0.0
# Since the load last hung clear on the tines: peak support impulse per kg and where it first touched down.
var landing_impact := 0.0
var landing_from := Vector3.INF
var _runners: Array[CollisionShape3D] = []
var _runner_widths := Vector2.ZERO
var _base_art: Node3D
var _cargo_art: Node3D
var _cargo_shape: CollisionShape3D
var _last_fork_position := Vector3.INF


func _ready() -> void:
	if cargo_kind == "container":
		_build_container()
		return
	if cargo_kind in INDUSTRIAL:
		_build_industrial()
		return
	if cargo_kind == "glass":
		damage_speed = minf(damage_speed, 0.95)
	for i: int in 3:
		_runners.append(_box(Vector3(0.10, SLOT_TOP, SIZE.z), Vector3.UP * SLOT_TOP * 0.5))
	_box(Vector3(SIZE.x, 0.045, SIZE.z), Vector3(0, SLOT_TOP + 0.0225, 0))
	var cargo_height := 0.30 if cargo_kind in ["crates", "bundle"] else 0.45
	var cargo_width := 2.55 if cargo_kind == "bundle" else 0.96
	_cargo_shape = _box(Vector3(cargo_width, cargo_height, 0.81), Vector3(0, 0.21 + cargo_height * 0.5, 0))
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
	elif not cargo_kind.is_empty():
		_venue_stock(art)
	else:
		Pieces.cartons(art, Vector3(0, SLOT_TOP + 0.045, 0), Vector2(0.96, 0.81), 0.45, 1, Basis.IDENTITY, Kit.MEDIUM, cargo_colour)
	_cargo_art = art.build(self, "Art")
	set_narrow_slots(narrow_slots)


func deck_footprint() -> Vector2:
	if cargo_kind in INDUSTRIAL:
		return INDUSTRIAL_DECK if cargo_kind != "casting" else Vector2(1.64, 1.20)
	return Vector2(SIZE.x, SIZE.z)


func pocket_height() -> float:
	if cargo_kind in INDUSTRIAL:
		return 0.20 if cargo_kind == "casting" else 0.28
	return SLOT_TOP


func load_footprint() -> Vector2:
	match cargo_kind:
		"container": return Vector2(CONTAINER_SIZE.x, CONTAINER_SIZE.z)
		"casting": return Vector2(3.40, 1.20)
		"bundle": return Vector2(2.55, SIZE.z)
		_: return deck_footprint()


func _build_container() -> void:
	add_to_group("empty_containers")
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.UP * CONTAINER_SIZE.y * 0.50
	_cargo_shape = _box(CONTAINER_SIZE - Vector3(0, 0.08, 0), center_of_mass + Vector3.UP * 0.04)
	for x: float in [-CONTAINER_CORNERS.x, CONTAINER_CORNERS.x]:
		for z: float in [-CONTAINER_CORNERS.y, CONTAINER_CORNERS.y]:
			_box(Vector3(0.19, 0.09, 0.19), Vector3(x, 0.045, z))
	var art := Kit.Builder.new()
	container_panels(art, Vector3.ZERO, cargo_colour)
	_cargo_art = art.build(self, "Container")


static func container_panels(art: Kit.Builder, at: Vector3, colour: Color) -> void:
	art.box(at + Vector3.UP * CONTAINER_SIZE.y * 0.50, CONTAINER_SIZE - Vector3(0.05, 0.025, 0.05), colour)
	var frame := colour.darkened(0.26)
	for side: float in [-1.0, 1.0]:
		for i: int in 26:
			art.box(at + Vector3(-2.82 + i * 0.225, 1.30, side * 1.205),
				Vector3(0.062, 2.27, 0.042), colour.lightened(0.13), 0.012)
		for y: float in [0.066, 2.515]:
			art.box(at + Vector3(0, y, side * 1.20), Vector3(6.02, 0.115, 0.085), frame)
		for z: float in [-CONTAINER_CORNERS.y, CONTAINER_CORNERS.y]:
			_container_corner(art, at + Vector3(side * CONTAINER_CORNERS.x, 0, z), frame)
	for rib: int in 9:
		art.box(at + Vector3(-3.013, 1.29, (rib - 4) * 0.229),
			Vector3(0.023, 2.20, 0.068), colour.lightened(0.075), 0.005)
	for side: float in [-1.0, 1.0]:
		_container_door(art, at, side, colour, frame)


static func _container_corner(art: Kit.Builder, at: Vector3, frame: Color) -> void:
	art.box(at + Vector3.UP * 1.295, Vector3(0.19, 2.33, 0.205), frame, 0.008)
	art.box(at + Vector3.UP * 0.062, Vector3(0.20, 0.124, 0.209), frame, 0.008)
	var cap := at + Vector3.UP * (CONTAINER_SIZE.y - 0.055)
	art.box(cap - Vector3.UP * 0.011, Vector3(0.195, 0.086, 0.202), frame, 0.006)
	# The aperture sits below the top surface where the spreader locks.
	art.box(cap + Vector3.UP * 0.045, Vector3(0.096, 0.004, 0.084), Kit.MAST)
	for side: float in [-1.0, 1.0]:
		art.box(cap + Vector3(side * 0.073, 0.050, 0), Vector3(0.049, 0.010, 0.19), Kit.STEEL)
		art.box(cap + Vector3(0, 0.050, side * 0.069), Vector3(0.097, 0.010, 0.052), Kit.STEEL)


static func _container_door(art: Kit.Builder, at: Vector3, side: float, colour: Color, frame: Color) -> void:
	art.box(at + Vector3(3.007, 1.28, side * 0.564), Vector3(0.020, 2.26, 1.11), colour.lightened(0.07), 0.006)
	art.box(at + Vector3(3.017, 1.28, side * 0.025), Vector3(0.023, 2.27, 0.033), frame)
	for y: float in [0.29, 2.27]:
		art.box(at + Vector3(3.028, y, side * 1.002), Vector3(0.033, 0.091, 0.28), frame, 0.007)
	for z: float in [side * 0.33, side * 0.83]:
		art.cylinder(at + Vector3(3.037, 1.29, z), 0.016, 2.11, Kit.STEEL)
		for y: float in [0.26, 1.20, 2.31]:
			art.box(at + Vector3(3.034, y, z), Vector3(0.044, 0.042, 0.07), frame, 0.007)
		art.box(at + Vector3(3.042, 1.06, z - 0.071), Vector3(0.024, 0.036, 0.16), Kit.MAST, 0.005)
	art.box(at + Vector3(3.022, 1.76, side * 0.61), Vector3(0.017, 0.164, 0.25),
		Kit.IVORY_DARK, 0.005)


func _build_industrial() -> void:
	var deck := deck_footprint()
	var casting := cargo_kind == "casting"
	var height := 0.52 if casting else 0.88
	var pocket := pocket_height()
	var cargo_at := Vector3(0.35 if casting else 0.0, pocket + 0.04 + height * 0.5, 0.0 if casting else 0.80 - load_centre)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = cargo_at
	var art := Kit.Builder.new()
	for side: float in [-1.0, 1.0]:
		var runner := Vector3(side * (deck.x * 0.5 - 0.09), pocket * 0.5, 0)
		var size := Vector3(0.17, pocket, deck.y)
		_box(size, runner)
		art.box(runner, size, Kit.MAST)
	_box(Vector3(deck.x, 0.04, deck.y), Vector3.UP * (pocket + 0.02))
	art.box(Vector3.UP * (pocket + 0.02), Vector3(deck.x, 0.04, deck.y), Kit.STEEL)
	var body_size := Vector3(3.40 if casting else deck.x - 0.08, height, deck.y - 0.10)
	_cargo_shape = _box(body_size, Vector3(0, cargo_at.y, 0) if casting else cargo_at)
	if cargo_kind == "coil":
		for x: float in [-0.38, 0.38]:
			var at := cargo_at + Vector3.RIGHT * x
			art.cylinder(at, 0.43, 0.69, Kit.STEEL, 0.0, Basis(Vector3.FORWARD, PI * 0.5), 24)
			for side: float in [-1.0, 1.0]:
				art.cylinder(at + Vector3.RIGHT * side * 0.35, 0.23, 0.026, Kit.MAST, 0.0, Basis(Vector3.FORWARD, PI * 0.5))
	elif casting:
		art.box(Vector3.UP * cargo_at.y, body_size, cargo_colour, 0.035)
		for x: float in [-1.46, -0.56, 0.55, 1.47]:
			art.box(Vector3(x, cargo_at.y + 0.23, 0), Vector3(0.15, 0.18, 1.14), cargo_colour.darkened(0.18))
	else:
		art.box(cargo_at, body_size, cargo_colour, 0.10)
		for z: float in [-0.32, 0.04, 0.4]:
			art.box(cargo_at + Vector3(0.84, 0.12, z), Vector3(0.04, 0.48, 0.13), Kit.MAST)
	_cargo_art = art.build(self, "IndustrialCargo")


func _venue_stock(art: Kit.Builder) -> void:
	const DECK := SLOT_TOP + 0.045
	match cargo_kind:
		"glass":
			for row: int in 3:
				for x: float in [-0.31, 0.0, 0.31]:
					var at := Vector3(x, DECK + 0.075 + 0.142 * row, 0)
					art.box(at, Vector3(0.30, 0.136, 0.79), cargo_colour.darkened(row * 0.035), 0.018)
					art.box(at + Vector3(0, 0.023, 0.398), Vector3(0.255, 0.055, 0.014), Kit.IVORY)
		"bundle":
			Timber.bundle(art, Vector3.UP * DECK, Vector2(2.55, 0.81), 0.30)
		"crates", "produce":
			var filled := cargo_kind == "produce"
			var height := 0.144
			for row: int in (3 if filled else 2):
				for x: float in [-0.245, 0.245]:
					for z: float in [-0.207, 0.207]:
						var at := Vector3(x, DECK + height * (row + 0.5), z)
						art.box(at, Vector3(0.474, 0.112, 0.40), cargo_colour.darkened(row * 0.055), 0.017)
						for rail: float in [-0.056, 0.052]:
							art.box(at + Vector3.UP * rail, Vector3(0.477, 0.022, 0.403), cargo_colour.lightened(0.22))
						if filled and row == 2:
							for offset: float in [-0.14, 0.0, 0.14]:
								art.cylinder(at + Vector3(offset, 0.058, 0), 0.042, 0.024,
									Color("a65b42") if x < 0.0 else Color("c5ad61"), 0.0, Basis.IDENTITY, 8)
		"bags":
			for row: int in 4:
				for side: float in [-1, 1]:
					var across := (row % 2 == 0)
					var at := Vector3(side * 0.235 if across else 0.0, DECK + 0.055 + row * 0.109,
						0.0 if across else side * 0.19)
					art.box(at, Vector3(0.455, 0.102, 0.76) if across else Vector3(0.92, 0.102, 0.36),
						Color("b4a18b").lightened(row * 0.025), 0.044)
					art.box(at + Vector3.UP * 0.054, Vector3(0.27, 0.006, 0.11), Color("9c6952"))
		"wrapped":
			art.box(Vector3(0, DECK + 0.22, 0), Vector3(0.96, 0.44, 0.81), cargo_colour, 0.035)
			for row: int in 5:
				art.box(Vector3(row * 0.014 - 0.036, DECK + 0.04 + row * 0.09, 0), Vector3(0.945, 0.027, 0.817),
					cargo_colour.lightened(0.14 + row * 0.03), 0.009)
			art.box(Vector3(-0.22, DECK + 0.25, 0.409), Vector3(0.20, 0.13, 0.008), Kit.IVORY)


func set_narrow_slots(narrow: bool) -> void:
	if _runners.is_empty():
		return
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
	var landing := 0.0
	for i: int in state.get_contact_count():
		if contract_stock and not cargo_damaged:
			impact += state.get_contact_impulse(i).length()
		var body := state.get_contact_collider_object(i) as RigidBody3D
		if body == null or body.collision_layer != 2:
			landing += state.get_contact_impulse(i).length()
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
		landing_impact = 0.0
		landing_from = Vector3.INF
	else:
		_last_fork_position = Vector3.INF
		if landing > 0.0:
			landing_impact = maxf(landing_impact, landing / mass)
			if not landing_from.is_finite():
				landing_from = state.transform.origin
	if contract_stock and not cargo_damaged and impact > mass * damage_speed:
		cargo_damaged = true
		if cargo_kind != "container" and cargo_kind not in INDUSTRIAL:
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
	if cargo_kind == "glass":
		for index: int in 3:
			var angle := -0.13 + 0.19 * index
			var at := base + Vector3(-0.32 + index * 0.32, 0.080, 0.04 * (index - 1))
			art.box(at, Vector3(0.30, 0.14, 0.74), cargo_colour.darkened(0.15), 0.024, Basis(Vector3.UP, angle))
		for index: int in 16:
			var at := base + Vector3(-0.42 + 0.056 * index, 0.157 + 0.009 * (index % 3), sin(index * 3.4) * 0.31)
			art.box(at, Vector3(0.039, 0.023, 0.105), Color("91bba1").darkened((index % 4) * 0.12),
				0.008, Basis(Vector3.UP, 0.67 * index))
	elif timber_bundle:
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
