extends Node3D

const Venues := preload("res://scripts/venue_catalogue.gd")
const Kit := preload("res://art/kit/service_kit.gd")
const Timber := preload("res://art/kit/timber.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const Pallet := preload("res://scripts/pallet.gd")
const Props := preload("res://scripts/scenery_props.gd")
const Details := preload("res://art/kit/venue_details.gd")
const PortMason := preload("res://art/kit/port_mason.gd")

var venue: String
var contract: Dictionary
var equipment: Node3D
var _accent: Color
var _art := Kit.Builder.new()
var _paint := Kit.Builder.new()
var _walker: Node3D
var _legs: Array[Node3D] = []
var _walking_to := 8.2
var _walk_time := 0.0
var _waiting := 0.0


func _ready() -> void:
	equipment = Node3D.new()
	equipment.name = "WorkEquipment"
	add_child(equipment)
	_accent = Venues.SITES[venue].accent
	if venue not in Venues.FIRST_WAVE:
		_industrial_site()
		Details.build(self, venue, _paint, _accent)
		_art.build(self, "Building")
		_paint.build(self, "FloorPaint", false, true)
		return
	var finish := Color("b4afa0") if venue == Venues.RIVERBEND else Kit.CONCRETE
	var north := Venues.TRAILER_MOUTH if venue == Venues.FOUNDRY else -Venues.DEPTH * 0.5
	var south := Venues.DEPTH * 0.5
	_block("Slab", Vector3(0, -0.14, (north + south) * 0.5), Vector3(Venues.WIDTH, 0.28, south - north), finish)
	for z: float in [-12.0, -6.0, 0.0, 6.0, 12.0]:
		if z >= north:
			_paint.stripe(Vector3(-10.8, 0.004, z), Vector3(10.8, 0.004, z), 0.018, finish.darkened(0.22))
	for x: float in [-5.0, 0.0, 5.0]:
		_paint.stripe(Vector3(x, 0.004, north + 0.20), Vector3(x, 0.004, 15.8), 0.018, finish.darkened(0.22))
	if venue == Venues.RIVERBEND:
		_lumber_shed()
	else:
		_building(5.9 if venue == Venues.NORTHLINE else 4.8)
		match venue:
			Venues.PINE: _produce_depot()
			Venues.NORTHLINE: _cold_store()
			Venues.FOUNDRY: _cross_dock()
	Details.build(self, venue, _paint, _accent)
	_art.build(self, "Building")
	_paint.build(self, "FloorPaint", false, true)


func reset(active: bool) -> void:
	Props.reset(equipment, active)
	if _walker != null:
		_walker.position.x = -8.2
		_walker.rotation.y = PI * 0.5
		_walking_to = 8.2
		_waiting = 5.0
		_walk_time = 0.0
		for leg: Node3D in _legs:
			leg.rotation.x = 0.0
		_walker.reset_physics_interpolation()


func wake_props_near(at: Vector3) -> void:
	Props.wake_near(equipment, at)


# Staff yield at the kerb while a truck occupies the crossing. They stop short further out for a
# truck with a blue spot.
func update_crossing(delta: float, truck_at: Vector3, blue_spot := false) -> bool:
	if _walker == null:
		return false
	var at := to_local(truck_at)
	var walking := absf(_walker.position.x) < 7.15
	if _waiting > 0.0:
		_waiting -= delta
	elif walking or not Venues.PINE_CROSSING.grow(2.7).has_point(Vector2(at.x, at.z)):
		# Stop short if a truck crowds the footpath.
		var give_way := 1.5 if blue_spot else 1.0
		if absf(at.z - _walker.position.z) > 1.30 * give_way or absf(at.x - _walker.position.x) > 2.0 * give_way:
			var direction := signf(_walking_to - _walker.position.x)
			_walker.rotation.y = direction * PI * 0.5
			_walker.position.x = move_toward(_walker.position.x, _walking_to, 1.28 * delta)
			_walk_time += delta * 9.0
			for index: int in _legs.size():
				_legs[index].rotation.x = sin(_walk_time + PI * index) * 0.37
		if is_equal_approx(_walker.position.x, _walking_to):
			_waiting = 8.0
			_walking_to = -_walking_to
			for leg: Node3D in _legs:
				leg.rotation.x = 0.0
	return walking and absf(at.z - _walker.position.z) < 4.4 and absf(at.x - _walker.position.x) < 5.2


func _building(height: float) -> void:
	var panel := Color("c5c5b9") if venue != Venues.NORTHLINE else Color("c4d1d2")
	var north := Venues.TRAILER_MOUTH if venue == Venues.FOUNDRY else -16.0
	var depth := 16.0 - north
	var centre := north + depth * 0.5
	for x: float in [-10.94, 10.94]:
		_block("Wall", Vector3(x, height * 0.5, centre), Vector3(0.18, height, depth), panel)
		for z: float in range(-14, 15, 4):
			if z >= north:
				_art.box(Vector3(x * 0.99, height * 0.5, z), Vector3(0.22, height, 0.11), _accent)
		_art.box(Vector3(x * 0.99, 0.35, centre), Vector3(0.20, 0.70, depth), _accent.darkened(0.30))
	_block("SouthWall", Vector3(0, height * 0.5, 15.92), Vector3(22, height, 0.18), panel)
	if venue != Venues.FOUNDRY:
		_block("NorthWall", Vector3(0, height * 0.5, -15.92), Vector3(22, height, 0.18), panel)
		_art.box(Vector3(0, 0.48, -15.80), Vector3(22, 0.96, 0.06), _accent)
	_art.box(Vector3(0, 0.48, 15.80), Vector3(22, 0.96, 0.06), _accent)
	_block("Roof", Vector3(0, height + 0.1, centre), Vector3(22, 0.2, depth), Color("a4acae"))
	for z: float in [-12, -6, 0, 6, 12]:
		if z < north:
			continue
		_art.box(Vector3(0, height - 0.21, z), Vector3(22, 0.33, 0.15), _accent.darkened(0.25))
		for x: float in [-6.5, 0.0, 6.5]:
			_art.box(Vector3(x, height - 0.42, z), Vector3(2.25, 0.07, 0.15), Color("fff2d6"))
			var light := OmniLight3D.new()
			light.position = Vector3(x, height - 0.53, z)
			light.omni_range = 10.0
			light.light_energy = 0.88 if venue == Venues.NORTHLINE else 0.72
			light.light_color = Color("e3f4ff") if venue == Venues.NORTHLINE else Color("fff3dd")
			add_child(light)
	if venue != Venues.NORTHLINE:
		_sign(Venues.SITES[venue].customer.to_upper(), Vector3(0, height - 1.02, north + 0.24), 0.41)


func _produce_depot() -> void:
	for block: Rect2 in Venues.obstacles(venue):
		_footprint("CoolerDivider", block, 2.35, _accent)
	for index: int in 3:
		var x := (index - 1) * 6.15
		_shutter(Vector3(x, 0, -14.95), 4.70, 2.82, _accent.lightened(0.18))
		_sign("COOLER  " + ["A", "B", "C"][index], Vector3(x, 3.03, -14.67), 0.34)
		for offset: float in [-2.39, 2.39]:
			_dock_guard(Vector3(x + offset, 0, -14.02))
		var van := Vector3(x, 0, 15.72)
		_shutter(van, 3.60, 2.9, Color("98978b"), PI)
		_sign("VAN  %d" % (index + 1), van + Vector3(0, 3.09, -0.06), 0.24, PI)
		Props.roll_cage(equipment, Vector3(x + 1.05, 0.002, 13.38), 0)
	for x: float in [-9.5, 9.5]:
		for z: float in [-8.8, -6.8, -4.8, 4.5, 7.1]:
			Props.stocked_pallet(equipment, Vector3(x, 0.003, z), PI * 0.5, true)
		for z: float in [-10.0, -3.5, 5.0, 11.5]:
			_paint.stripe(Vector3(x * 0.9, 0.008, z), Vector3(x * 0.9, 0.008, z + 1.1), 0.055, Kit.ENAMEL)
		for z: float in [-6.2, 7.0]:
			_art.box(Vector3(signf(x) * 10.80, 3.41, z), Vector3(0.14, 0.69, 3.75), _accent)
			for pane: float in [-1.22, 0.0, 1.22]:
				_art.box(Vector3(signf(x) * 10.715, 3.42, z + pane),
					Vector3(0.054, 0.49, 1.13), Color("9bb3b1"))
	var path := Venues.PINE_CROSSING
	for column: int in 23:
		var x := path.position.x + (column + 0.5) * path.size.x / 23.0
		_paint.stripe(Vector3(x, 0.012, path.position.y), Vector3(x, 0.012, path.end.y), 0.23, Kit.IVORY)
	var crossing_post := Vector3(-8.85, 0.69, 1.9)
	const POST_WIDTH := 0.055
	_art.box(crossing_post, Vector3(POST_WIDTH, 1.38, POST_WIDTH), Kit.MAST)
	var crossing_sign := crossing_post + Vector3(POST_WIDTH * 0.5, 0.67, 0)
	Kit.wall_sign(self, _art, "PEDESTRIAN CROSSING", crossing_sign, Vector2(2.5, 0.32), 0.16, PI * 0.5)
	_build_walker()


func _build_walker() -> void:
	_walker = Node3D.new()
	_walker.name = "ProduceWorker"
	add_child(_walker)
	_walker.position = Vector3(-8.2, 0, 1.0)
	var person := Kit.Builder.new()
	person.box(Vector3(0, 1.19, 0), Vector3(0.35, 0.50, 0.22), Color("e59d42"), 0.05)
	person.box(Vector3(0, 1.04, 0), Vector3(0.36, 0.045, 0.24), Kit.IVORY, 0.01)
	person.cylinder(Vector3(0, 1.53, 0), 0.10, 0.19, Color("b98560"), 0.018)
	person.cylinder(Vector3(0, 1.65, 0), 0.13, 0.06, Kit.ENAMEL, 0.014)
	for side: float in [-1.0, 1.0]:
		person.box(Vector3(side * 0.219, 1.12, 0), Vector3(0.090, 0.42, 0.112), Kit.INK_LIGHT, 0.02)
		var leg := Node3D.new()
		_walker.add_child(leg)
		leg.position = Vector3(side * 0.101, 0.91, 0)
		var clothes := Kit.Builder.new()
		clothes.box(Vector3(0, -0.42, 0), Vector3(0.14, 0.79, 0.15), Kit.INK, 0.02)
		clothes.box(Vector3(0, -0.855, 0.06), Vector3(0.154, 0.11, 0.26), Kit.MAST, 0.02)
		clothes.build(leg, "BootAndTrouser")
		_legs.append(leg)
	person.build(_walker, "Workwear")


func _lumber_shed() -> void:
	var blocks := Venues.obstacles(venue)
	for index: int in blocks.size() - 1:
		var post := blocks[index]
		_footprint("CanopyPost", post, 4.20, _accent)
		_footprint("PostShoe", post.grow(0.035), 0.22, Kit.ENAMEL)
	for x: float in [-4.3, 4.3]:
		_art.box(Vector3(x, 4.07, -0.1), Vector3(0.26, 0.4, 25.0), _accent)
	for z: float in [-12.0, -6.0, 0, 6.0, 11.8]:
		_art.box(Vector3(0, 4.24, z), Vector3(10.4, 0.27, 0.19), _accent)
	_block("CanopyRoof", Vector3(0, 4.49, 0), Vector3(10.65, 0.23, 26.6), Color("96918a"))
	var fascia := Vector3(0, 4.13, 13.33)
	const FASCIA_DEPTH := 0.12
	const CAPTION := "RIVERBEND  /  CUSTOMER PICKUP"
	_art.box(fascia, Vector3(7.5, 0.52, FASCIA_DEPTH), _accent)
	Kit.wall_sign(self, _art, CAPTION, fascia + Vector3.BACK * FASCIA_DEPTH * 0.5, Vector2(7.2, 0.46), 0.29)
	Kit.wall_sign(self, _art, CAPTION, fascia + Vector3.FORWARD * FASCIA_DEPTH * 0.5, Vector2(7.2, 0.46), 0.29, PI)
	for x: float in [-10.8, 10.8]:
		_block("Perimeter", Vector3(x, 0.61, 0), Vector3(0.11, 1.22, 32), Kit.STEEL)
		for z: float in range(-14, 16, 2):
			Pieces.fence(_art, Vector3(x, 0, z), PI * 0.5)
	_flatbed(blocks.back())
	_shed_surroundings()
	for z: float in [-9.4, 3.1]:
		var light := OmniLight3D.new()
		light.position = Vector3(0, 4.24, z)
		light.light_color = Color("fff0ce")
		light.light_energy = 0.54
		light.omni_range = 8.4
		add_child(light)
	for z: float in [-7.6, -4.1, 1.2, 4.7]:
		Props.stocked_pallet(equipment, Vector3(-9.15, 0.004, z), 0, true)
	for z: float in [-7.7, 5.0, 13.2]:
		Props.pallet(equipment, Vector3(9.3, 0.004, z), 0)


func _shed_surroundings() -> void:
	_art.box(Vector3(2.0, -0.35, 0), Vector3(85, 0.13, 88), Color("989282"))
	_art.box(Vector3(0, -0.29, -24), Vector3(10.0, 0.11, 23.0), Color("767776"))
	_art.box(Vector3(0, -0.29, 24), Vector3(10.0, 0.11, 23.0), Color("767776"))
	for side: float in [-1.0, 1.0]:
		var warehouse := Vector3(side * 22, 2.72, -15.4)
		_art.box(warehouse, Vector3(13.5, 5.4, 18.5), Color("a9a699"), 0.035)
		_art.box(warehouse + Vector3.UP * 2.71, Vector3(14.0, 0.16, 19.0), _accent.darkened(0.28))
		for z: float in [-8.0, -3.2, 1.6, 6.4]:
			var at := warehouse + Vector3(-side * 6.77, -0.90, z)
			_art.box(at, Vector3(0.095, 3.5, 3.6), Color("888b83"), 0.017)
			for sill: float in [-1.5, -0.98, -0.46, 0.06, 0.58, 1.10, 1.62]:
				_art.box(at + Vector3(-side * 0.057, sill, 0), Vector3(0.035, 0.022, 3.51), Color("707770"))
	for z: float in [-12.9, 0.3, 12.25]:
		_paint.stripe(Vector3(-3.56, 0.010, z), Vector3(3.56, 0.010, z), 0.055, Kit.ENAMEL)


func _flatbed(footprint: Rect2) -> void:
	var centre := footprint.get_center()
	var at := Vector3(centre.x, 0, centre.y)
	_block("ParkedFlatbed", at + Vector3.UP * 0.73, Vector3(footprint.size.x, 1.46, footprint.size.y),
		Kit.STEEL, false)
	var steel := Color("7b7770")
	var cab := at + Vector3(0, 1.48, -1.95)
	_art.box(cab, Vector3(2.55, 1.46, 2.01), _accent, 0.11)
	_art.box(cab + Vector3(0, 0.60, -0.13), Vector3(2.37, 0.23, 1.67), _accent.lightened(0.08), 0.065)
	_art.box(cab + Vector3(0, 0.25, -1.02), Vector3(2.23, 0.47, 0.054), Kit.MAST, 0.042)
	_art.box(cab + Vector3(0, 0.27, -1.052), Vector3(2.02, 0.35, 0.027), Color("82959a"), 0.030)
	_art.box(cab + Vector3(0, -0.40, -1.06), Vector3(1.28, 0.26, 0.04), Kit.MAST, Kit.LIGHT)
	_art.box(at + Vector3(0, 0.69, -2.91), Vector3(2.53, 0.19, 0.14), steel, Kit.LIGHT)
	for side: float in [-1.0, 1.0]:
		var window := cab + Vector3(side * 1.285, 0.26, -0.14)
		_art.box(window, Vector3(0.055, 0.54, 1.19), Kit.MAST, Kit.LIGHT)
		_art.box(window + Vector3(side * 0.034, 0, -0.01), Vector3(0.024, 0.45, 1.04), Color("788b91"), Kit.LIGHT)
		_art.box(window + Vector3(side * 0.034, -0.43, 0.39), Vector3(0.03, 0.05, 0.24), Kit.MAST)
		_art.box(cab + Vector3(side * 1.285, -0.65, 0.21), Vector3(0.10, 0.13, 0.68), steel, Kit.LIGHT)
		_art.box(cab + Vector3(side * 0.98, -0.37, -1.055), Vector3(0.31, 0.19, 0.042), Kit.IVORY, Kit.LIGHT)
		var outside := at + Vector3(side * 1.28, 1.03, 0.99)
		_art.box(outside, Vector3(0.11, 0.22, 3.83), Kit.MAST, Kit.LIGHT)
		for z: float in [-2.05, 1.34, 2.25]:
			var hub := at + Vector3(side * 1.13, 0.43, z)
			var axle := Basis(Vector3.FORWARD, PI * 0.5)
			_art.cylinder(hub, 0.42, 0.36, Kit.TIRE, 0.0, axle, 20)
			_art.cylinder(hub + Vector3.RIGHT * side * 0.184, 0.22, 0.038, steel, 0.0, axle, 14)
			_art.cylinder(hub + Vector3.RIGHT * side * 0.207, 0.075, 0.036, Kit.MAST, 0.0, axle, 12)
		for z: float in [-0.56, 1.02, 2.50]:
			_art.box(outside + Vector3(side * 0.063, 0, z - 0.99), Vector3(0.018, 0.067, 0.22), Kit.TIP)
		_art.box(at + Vector3(side * 0.93, 0.91, 2.956), Vector3(0.30, 0.125, 0.045), Color("9e4438"))
	_art.box(at + Vector3(0, 0.77, 0.89), Vector3(1.29, 0.29, 4.14), Kit.MAST, Kit.LIGHT)
	_art.box(at + Vector3(0, 1.125, 1.00), Vector3(2.60, 0.14, 3.86), steel, Kit.LIGHT)
	_art.box(at + Vector3(0, 0.53, 2.92), Vector3(2.40, 0.145, 0.11), Kit.MAST)
	for z: float in [0.20, 1.76]:
		_art.box(at + Vector3(0, 1.235, z), Vector3(2.40, 0.08, 0.13), Kit.PINE_DARK)
	Timber.bundle(_art, at + Vector3(0, 1.275, 0.98), Vector2(2.28, 2.31), 0.43)


func _cold_store() -> void:
	var blocks := Venues.obstacles(venue)
	var entrance: Vector2 = Venues.AIRLOCK_DOORS.back()
	_sign("NORTHLINE COLD STORAGE", Vector3(entrance.x, 3.84, entrance.y + 0.26), 0.40)
	for index: int in blocks.size() - Venues.SHELF_X.size():
		_footprint("InsulatedPartition", blocks[index], 5.9, Color("b9c9cc"))
	for index: int in Venues.AIRLOCK_DOORS.size():
		var door: Vector2 = Venues.AIRLOCK_DOORS[index]
		var height := 2.82
		_portal(Vector3(door.x, 0, door.y), Venues.AIRLOCK_WIDTH, height, 5.9, "FREEZER" if index == 0 else "AIRLOCK")
		for x: float in [-1.0, 1.0]:
			_art.box(Vector3(door.x + x * (Venues.AIRLOCK_WIDTH * 0.5 + 0.07), 0.52, door.y), Vector3(0.19, 1.04, 0.35), Kit.ENAMEL)
	for x: float in Venues.SHELF_X:
		_reserve_rack(x)
	for x: float in [-8.9, 8.9]:
		for z: float in [4.2, 6.3, 12.6]:
			Props.roll_cage(equipment, Vector3(x, 0.003, z), 0)
	for x: float in [-8.6, 8.6]:
		_shutter(Vector3(x, 0, 15.76), 3.1, 2.8, _accent.lightened(0.22), PI)
		for z: float in [-14.25, -12.6]:
			_art.box(Vector3(x, 5.48, z), Vector3(2.8, 0.42, 0.72), Color("8b9fa1"), 0.03)
			for offset: float in [-0.64, 0.64]:
				_art.cylinder(Vector3(x + offset, 5.48, z + 0.37), 0.18, 0.034, Kit.MAST, 0.0, Basis(Vector3.RIGHT, PI * 0.5))


func _reserve_rack(x: float) -> void:
	var z := Venues.SHELF_Z
	var frame := Props.rack("FreezerRack", Vector3(x, 0, z))
	frame.mass = 410.0
	for dx: float in [-1.18, 1.18]:
		for dz: float in [-0.93, 0.76]:
			var foot := Props.box(frame, Vector3(0.14, 0.13, 0.14), Vector3(dx, 0.065, dz))
			frame.supports.append(foot)
			var upright := Vector3(dx, 2.62, dz)
			Props.box(frame, Vector3(0.11, 5.0, 0.11), upright)
			_art.box(Vector3(x, 0, z) + Vector3(dx, 0.05, dz), Vector3(0.2, 0.10, 0.2), Kit.STEEL)
	var art := Kit.Builder.new()
	for dx: float in [-1.18, 1.18]:
		for dz: float in [-0.93, 0.76]:
			art.box(Vector3(dx, 2.61, dz), Vector3(0.11, 5.02, 0.11), _accent)
	var top := 3.65
	for pickup: Vector3 in contract.pickups:
		if is_equal_approx(pickup.x, global_position.x + x) and pickup.y > 0.0:
			top = pickup.y
	for y: float in [0.72, 1.85, top]:
		var deck := Vector3(0, y - 0.047, -0.10)
		var extent := Vector3(2.25, 0.094, 1.63)
		Props.box(frame, extent, deck)
		art.box(deck, extent, Kit.INK_LIGHT)
		art.box(Vector3(0, y - 0.05, 0.723), Vector3(2.24, 0.10, 0.045), Color("b26e48"))
	art.build(frame, "Shelves")
	Props.place(equipment, frame)
	Props.stocked_pallet(equipment, Vector3(x + 0.36, 0.722, z), 0, true)
	_sign("F%d" % (Venues.SHELF_X.find(x) + 1), Vector3(x, 4.59, z + 0.80), 0.25)


func _cross_dock() -> void:
	var blocks := Venues.obstacles(venue)
	var depth := Venues.TRAILER_MOUTH - Venues.TRAILER_NOSE
	var centre_z := Venues.TRAILER_NOSE + depth * 0.5
	_block("LowerVehicleApron", Vector3(0, -1.38, -12.15), Vector3(22, 0.24, 10.3), Color("807d72"))
	for wall: Rect2 in blocks.slice(Venues.TRAILERS.size() * 3):
		var at := wall.get_center()
		_block("DockWall", Vector3(at.x, 1.77, at.y), Vector3(wall.size.x, 6.06, wall.size.y),
			Color("b8bcb4"))
	for index: int in Venues.TRAILERS.size():
		var spec: Vector3 = Venues.TRAILERS[index]
		for wall: Rect2 in blocks.slice(index * 3, index * 3 + 3):
			_footprint("TrailerWall", wall, spec.z + 0.12, Color("a3abb0"))
		_block("TrailerDeck", Vector3(spec.x, -0.11, centre_z), Vector3(spec.y + 0.22, 0.22, depth), Color("77736a"))
		_block("TrailerRoof", Vector3(spec.x, spec.z + 0.07, centre_z),
			Vector3(spec.y + 0.27, 0.14, depth), Color("aab3b4"))
		for side: float in [-1.0, 1.0]:
			for z: float in [-12.3, -11.0]:
				_art.cylinder(Vector3(spec.x + side * spec.y * 0.49, -0.74, z),
					0.47, 0.35, Kit.TIRE, 0.025, Basis(Vector3.FORWARD, PI * 0.5))
		_portal(Vector3(spec.x, 0, Venues.TRAILER_MOUTH), spec.y, spec.z, 4.8,
			"INBOUND" if index == 0 else "OUTBOUND")
		for dx: float in [-1.0, 1.0]:
			_dock_guard(Vector3(spec.x + dx * (spec.y * 0.5 + 0.16), 0, Venues.TRAILER_MOUTH + 0.52))
			var x := spec.x + dx * (spec.y * 0.5 - 0.04)
			_paint.stripe(Vector3(x, 0.012, Venues.TRAILER_NOSE), Vector3(x, 0.012, Venues.TRAILER_MOUTH + 1.5),
				0.079, Kit.ENAMEL)
		for z: float in [-13.0, -10.5, -8.6]:
			_art.box(Vector3(spec.x, spec.z - 0.024, z), Vector3(0.52, 0.034, 0.15), Kit.IVORY)
		_art.box(Vector3(spec.x, 0.010, Venues.TRAILER_MOUTH + 0.08), Vector3(spec.y, 0.016, 0.49), Kit.STEEL)
	for x: float in [-9.4, -1.3, 0.5, 8.6]:
		_art.box(Vector3(x, 3.30, Venues.TRAILER_MOUTH + 0.15), Vector3(1.72, 0.41, 0.09), _accent.lightened(0.31))
		_art.box(Vector3(x, 3.30, Venues.TRAILER_MOUTH + 0.206), Vector3(1.53, 0.29, 0.035), Color("9aaeb9"))
	var desk := Venues.FOUNDRY_DESK
	_block("ManifestDesk", desk + Vector3.UP * 0.54, Vector3(1.56, 1.08, 0.64), _accent)
	_art.box(desk + Vector3.UP * 1.105, Vector3(1.67, 0.05, 0.74), Kit.IVORY_DARK)
	_art.box(desk + Vector3(0.44, 1.143, 0), Vector3(0.29, 0.02, 0.21), Kit.IVORY)
	for x: float in [-0.51, 0.51]:
		_art.box(desk + Vector3(x, 1.37, -0.31), Vector3(0.033, 0.51, 0.043), Kit.STEEL)
	Kit.wall_sign(self, _art, "FOUNDRY CHECK-IN", desk + Vector3(0, 1.60, -0.33),
		Vector2(1.53, 0.28), 0.19, PI)
	for x: float in [-9.5, 9.6]:
		for z: float in [-5.8, -2.5, 13.8]:
			Props.roll_cage(equipment, Vector3(x, 0.003, z), 0)


func _portal(at: Vector3, width: float, clearance: float, height: float, caption: String) -> void:
	var header := height - clearance
	_block("DoorHeader", at + Vector3.UP * (clearance + header * 0.5),
		Vector3(width, header, 0.24), _accent)
	for side: float in [-1.0, 1.0]:
		_art.box(at + Vector3(side * (width * 0.5 + 0.06), clearance * 0.5, 0),
			Vector3(0.11, clearance, 0.26), Kit.STEEL)
	Kit.wall_sign(self, _art, caption, at + Vector3(0, clearance + 0.35, 0.123),
		Vector2(width - 0.26, 0.40), 0.28)


func _shutter(at: Vector3, width: float, height: float, colour: Color, yaw := 0.0) -> void:
	_art.box(at + Vector3.UP * height * 0.5, Vector3(width, height, 0.095), colour)
	var facing := cos(yaw)
	for y: int in range(1, int(height / 0.14)):
		_art.box(at + Vector3(0, y * 0.14, 0.071 * facing), Vector3(width, 0.024, 0.043), colour.darkened(0.17))
	for side: float in [-1.0, 1.0]:
		_art.box(at + Vector3(side * width * 0.5, height * 0.5, 0), Vector3(0.10, height, 0.16), _accent.darkened(0.30))


func _dock_guard(at: Vector3) -> void:
	_block("DockBollard", at + Vector3.UP * 0.44, Vector3(0.15, 0.88, 0.15), Kit.ENAMEL)
	_art.box(at + Vector3.UP * 0.68, Vector3(0.16, 0.12, 0.16), Kit.MAST, 0.012)


func _industrial_site() -> void:
	var extent := Venues.extent(venue)
	var half := extent * 0.5
	var floor_colour := Color("77786f") if venue != Venues.MERIDIAN else Color("a8a79c")
	if venue != Venues.MERIDIAN and venue != Venues.PORT_MASON:
		_industrial_surroundings(half)
	if venue == Venues.GRANITE:
		var gravel := _floor_panel("GravelLoop", Vector3(0, -0.18, 0), Vector3(extent.x, 0.34, 32.0), Color("928671"), 48.0)
		gravel.set_meta("ground", &"gravel")
		for side: float in [-1.0, 1.0]:
			_floor_panel("ConcreteApron", Vector3(0, -0.20, side * 22.5), Vector3(extent.x, 0.40, 13.02), floor_colour, 5.2)
	else:
		_floor_panel("PavedSlab", Vector3(0, -0.20, 0), Vector3(extent.x, 0.40, extent.y), floor_colour, 5.2)
	for side: float in [-1.0, 1.0]:
		var edge := side * (half.x - 0.30)
		_block("PerimeterKerb", Vector3(edge, 0.13, 0), Vector3(0.38, 0.26, extent.y - 0.20), _accent.darkened(0.4))
	for z: float in [-half.y + 0.4, half.y - 0.4]:
		_paint.stripe(Vector3(-half.x + 0.6, 0.008, z), Vector3(half.x - 0.6, 0.008, z),
			0.10, Kit.IVORY.darkened(0.23))
	for side: float in [-1.0, 1.0]:
		for n: int in 5:
			var z := side * (2.8 + 3.6 * n)
			var x := half.x - 2.8 if venue != Venues.PORT_MASON else 20.9
			_paint.stripe(Vector3(x, 0.01, z), Vector3(x, 0.01, z + 1.8), 0.10, Kit.IVORY)
	match venue:
		Venues.GRANITE:
			_precast_works()
		Venues.MERIDIAN:
			_beverage_works()
		Venues.REDSTONE:
			_steel_works()
		Venues.PORT_MASON:
			_intermodal_works()


func _floor_panel(label: String, at: Vector3, extent: Vector3, colour: Color, joint: float) -> StaticBody3D:
	var body := _block(label, at, extent, colour, false)
	var skin := MeshInstance3D.new()
	skin.mesh = BoxMesh.new()
	skin.mesh.size = extent
	skin.material_override = Kit.floor_material(colour, joint)
	body.add_child(skin)
	return body


func _industrial_surroundings(half: Vector2) -> void:
	_art.box(Vector3(0, -0.35, 0), Vector3(half.x * 2.0 + 90.0, 0.26, half.y * 2.0 + 98.0), Color("777862"))
	var rail := Color("555f58")
	for side: float in [-1.0, 1.0]:
		var x := (half.x + 0.48) * side
		for y: float in [0.32, 1.70]:
			_art.box(Vector3(x, y, 0), Vector3(0.04, 0.04, half.y * 2.0), rail)
		for z: int in range(-floori(half.y / 3.5), floori(half.y / 3.5) + 1):
			_art.box(Vector3(x, 0.92, z * 3.50), Vector3(0.085, 1.84, 0.085), rail)
		var north := -half.y - 0.38
		for y: float in [0.32, 1.70]:
			_art.box(Vector3(half.x * 0.56 * side, y, north), Vector3(half.x * 0.88, 0.045, 0.045), rail)
		for index: int in range(2, floori(half.x / 2.9) + 1):
			_art.box(Vector3(index * 2.9 * side, 0.92, north), Vector3(0.085, 1.84, 0.085), rail)
	var wall := Color("777d79")
	for index: int in 7:
		var x := half.x * 0.48 + index * 4.1 - 12.3
		var at := Vector3(x, 2.75, -half.y - 12.0)
		_art.box(at, Vector3(4.08, 5.50, 7.3), wall.lightened(index % 2 * 0.045))
		_art.box(at + Vector3(0, 2.77, 0), Vector3(4.10, 0.30, 7.48), rail)
		_art.box(at + Vector3(0, 0.58, 3.66), Vector3(2.41, 0.46, 0.06), Color("485c60"))
		for rib: float in [-1.89, -1.11, -0.34, 0.43, 1.2, 1.86]:
			_art.box(at + Vector3(rib, -0.28, 3.65), Vector3(0.045, 4.58, 0.055), wall.lightened(0.12))
	# Trees are beyond the fence and leave the working lanes open.
	for index: int in 13:
		var x := -half.x - 6.0 - (index % 3) * 2.9
		var z := -half.y - 11.7 + index * (half.y * 2.0 + 18.0) / 13.0
		var height := 5.3 + 1.20 * sin(index * 2.7)
		_art.cylinder(Vector3(x, height * 0.34, z), 0.15, height * 0.70, Color("665c4d"), 0.0, Basis.IDENTITY, 8)
		for row: int in 3:
			var branches := CylinderMesh.new()
			branches.bottom_radius = 1.34 - row * 0.23
			branches.top_radius = 0.22
			branches.height = height * 0.37
			branches.radial_segments = 8
			branches.rings = 0
			var at := Vector3(x + 0.06 * row, height * (0.47 + row * 0.15), z)
			_art.add(branches, Transform3D(Basis(Vector3.UP, index * 0.47), at),
				Color("586b50").darkened(row * 0.038))


func _precast_works() -> void:
	var foundation := Venues.GRANITE_CRANE
	_footprint("CraneFoundation", foundation, 0.64, Color("aaa18c"))
	for x: float in [-4.1, 4.1]:
		for z: float in [-2.58, 2.58]:
			_block("GantryColumn", Vector3(x, 3.40, z), Vector3(0.42, 5.80, 0.50), _accent)
		_art.box(Vector3(x, 6.37, 0), Vector3(0.55, 0.56, 6.05), _accent)
	_art.box(Vector3(0, 6.95, -0.25), Vector3(8.9, 0.52, 0.42), _accent)
	_art.box(Vector3(1.1, 6.49, -0.25), Vector3(0.85, 0.45, 0.70), Kit.MAST)
	_art.cylinder(Vector3(1.1, 5.40, -0.25), 0.025, 1.93, Kit.MAST)
	_art.box(Vector3(1.1, 4.40, -0.25), Vector3(0.44, 0.14, 0.17), Kit.TIP)
	for x: float in [-4.1, 4.1]:
		for z: float in [-2.58, 2.58]:
			_art.box(Vector3(x, 0.72, z), Vector3(0.66, 0.14, 0.67), Kit.MAST)
			_art.box(Vector3(x, 4.9, z * 0.81), Vector3(0.20, 1.93, 0.19), _accent.darkened(0.12),
				0.0, Basis(Vector3.RIGHT, signf(z) * 0.39))
	for x: float in [-13.8, -8.2, -2.6]:
		_art.cylinder(Vector3(x, 4.70, -33.1), 1.65, 7.0, Color("93968d"), 0.0, Basis.IDENTITY, 16)
		_art.cylinder(Vector3(x, 8.29, -33.1), 1.72, 0.25, Kit.STEEL, 0.0, Basis.IDENTITY, 16)
		for offset: float in [-1.12, 1.12]:
			_art.box(Vector3(x + offset, 0.68, -33.1), Vector3(0.22, 2.0, 0.22), Kit.MAST)
	for x: float in [-7.1, 7.1]:
		_paint.stripe(Vector3(x, -0.004, -14), Vector3(x, -0.004, 14), 0.09, Kit.IVORY)
	for at: Vector3 in contract.drops:
		if at.y <= 0.0:
			continue
		var local := to_local(at)
		for x: float in [-1.34, 1.34]:
			var top := local.y + 0.24
			_block("CastingDunnage", Vector3(local.x + x, top * 0.5, local.z),
				Vector3(0.44, top, 1.07), Color("7f6247"))
	for x: float in [-15.8, -11.5, -7.2]:
		_block("BlankCasting", Vector3(x, 0.21, -25.5), Vector3(3.4, 0.42, 1.25), Color("a29e91"))
	for x: float in [-2.24, 2.24]:
		_art.box(Vector3(x, 1.40, 3.18), Vector3(0.075, 1.52, 0.075), Kit.MAST)
	Kit.wall_sign(self, _art, "GRANITE PRECAST   /   CRANE LOOP", Vector3(0, 2.15, 3.22),
		Vector2(6.60, 0.55), 0.37)
	for x: float in [-0.69, 0.69]:
		_art.box(Vector3(x, 1.01, 29.47), Vector3(0.077, 2.02, 0.077), Kit.MAST)
	Kit.wall_sign(self, _art, "DUNNAGE ROW", Vector3(0, 2.02, 29.43), Vector2(2.9, 0.47), 0.32, PI)


func _beverage_works() -> void:
	var half := Venues.extent(venue) * 0.5
	for side: float in [-1.0, 1.0]:
		_block("Wall", Vector3(side * (half.x - 0.22), 2.8, 0), Vector3(0.17, 5.6, half.y * 2.0), Color("c6cdc5"))
		_block("EndWall", Vector3(0, 2.8, side * 19.8), Vector3(half.x * 2, 5.6, 0.18), Color("c6cdc5"))
	_block("PlantRoof", Vector3(0, 5.68, 0), Vector3(26.8, 0.19, 40.0), Color("b7c3ba"))
	for z: float in [-16.5, -8.1, 0.0, 8.1, 16.5]:
		_art.box(Vector3(0, 5.52, z), Vector3(26.2, 0.19, 0.18), _accent)
		for x: float in [-8.0, 0.0, 8.0]:
			_art.box(Vector3(x, 5.37, z), Vector3(2.4, 0.045, 0.11), Kit.IVORY)
	for x: float in [-6.0, 6.0]:
		for z: float in [-10.0, 9.0]:
			var light := OmniLight3D.new()
			light.position = Vector3(x, 4.95, z)
			light.light_color = Color("fff6dc")
			light.light_energy = 0.95
			light.omni_range = 15.0
			light.omni_attenuation = 1.2
			add_child(light)
	for x: float in Venues.MERIDIAN_SHELF_X:
		var shelf := Venues.returns_shelf(x)
		_block("ReturnsShelf", Vector3(x, 1.37, shelf.get_center().y),
			Vector3(shelf.size.x, 2.74, shelf.size.y), Kit.STEEL, false)
	_footprint("BottlingEquipment", Venues.MERIDIAN_LINE, 1.24, Color("77878b"))
	for x: float in [-9.0, -6.3, -3.6, -0.9, 1.8, 4.5]:
		_art.box(Vector3(x, 1.30, 0.0), Vector3(1.75, 0.18, 0.85), Color("6e847c"))
		_art.cylinder(Vector3(x, 1.56, 0), 0.31, 0.53, Color("9aa4a0"))
		_art.box(Vector3(x, 0.85, 1.32), Vector3(1.72, 0.61, 0.08), _accent.darkened(0.32))
		_art.box(Vector3(x, 1.87, -0.36), Vector3(0.07, 0.34, 0.075), Kit.MAST)
		_art.box(Vector3(x, 2.05, -0.36), Vector3(0.13, 0.09, 0.13), Kit.ENAMEL)
		for side: float in [-0.93, 0.93]:
			_art.box(Vector3(x, 1.82, side), Vector3(0.086, 1.25, 0.091), Kit.STEEL)
	for rail: float in [-0.93, 0.93]:
		_art.box(Vector3(-2.55, 1.55, rail), Vector3(15.7, 0.10, 0.08), Kit.STEEL)
		_art.box(Vector3(-2.55, 2.45, rail), Vector3(15.7, 0.13, 0.16), Color("9ba4a2"))
	for index: int in Venues.MERIDIAN_PLATES.size():
		var at: Vector3 = Venues.MERIDIAN_PLATES[index]
		var width := 12.55 if index == 0 else 8.30
		var plate := _block("DockPlate", at + Vector3.UP * 0.020, Vector3(width, 0.043, 1.10), Kit.STEEL)
		plate.set_meta("steel_contact", true)
		for sign: float in [-1.0, 1.0]:
			_paint.stripe(at + Vector3(-width * 0.5, 0.047, sign * 0.49),
				at + Vector3(width * 0.5, 0.047, sign * 0.49), 0.055, Kit.ENAMEL)
	for x: float in [-9.0, -4.2, 0.6, 5.4, 10.2]:
		_shutter(Vector3(x, 0, -19.67), 3.45, 3.20, _accent)
	_sign("MERIDIAN   /   BOTTLING LINE", Vector3(0, 4.03, -19.60), 0.45)
	_sign("RETURNS   /   KEEP EAST LANE CLEAR", Vector3(0, 3.89, 19.60), 0.38, PI)
	for x: float in [-10.3, -7.9, -5.5]:
		Props.carton(equipment, Vector3(x, 0.003, 16.5), Vector3(0.62, 0.69, 0.66), 0.0, 75.0, true)


func _steel_works() -> void:
	_footprint("InspectionShed", Venues.REDSTONE_INSPECTION, 4.60, Color("867772"))
	_art.box(Vector3(-2.5, 4.66, -2.3), Vector3(13.7, 0.22, 6.24), Kit.MAST)
	for x: float in [-6.9, -2.5, 1.9]:
		_shutter(Vector3(x, 0, 0.65), 3.42, 3.48, _accent)
	_sign("REDSTONE   /   STEEL INSPECTION", Vector3(-2.5, 4.05, 0.78), 0.41)
	for x: float in [-18.0, -11.0, -4.0, 3.0, 10.0, 17.0]:
		var base := Vector3(x, 0.25, -26.1)
		_block("CoilStoragePlinth", base, Vector3(3.1, 0.5, 2.2), Kit.CONCRETE.darkened(0.18))
		Details.coil_cradle(_art, base, x != -11.0 and x != 10.0)
	for x: float in [-21.0, 8.0, 21.0]:
		_paint.stripe(Vector3(x, 0.009, -24), Vector3(x, 0.009, 22.5), 0.10, Kit.IVORY)


func _intermodal_works() -> void:
	_footprint("RailShed", Venues.PORT_RAIL_SHED, 4.75, PortMason.SHED_PANEL)
	PortMason.build(self, _art, _paint)
	var slots := [-24.0, -15.5, -7.0, 1.5, 10.0, 18.5]
	for z: float in [-32.8, 33.1]:
		for slot: int in slots.size():
			var colour: Color = PortMason.STOCK[(slot + (1 if z < 0.0 else 0)) % PortMason.STOCK.size()]
			_container_base(Vector3(slots[slot], 0, z), colour)
	if contract.get("stack", false):
		for drop: Vector3 in contract.drops:
			_container_base(to_local(drop) * Vector3(1, 0, 1), Color("648184"))
	Kit.wall_sign(self, _art, "EMPTY INSPECTION", Vector3(1.5, 1.95, 31.86),
		Vector2(4.7, 0.52), 0.36, PI)


func _container_base(at: Vector3, colour: Color) -> void:
	_block("ContainerSupport", at + Vector3.UP * Pallet.CONTAINER_SIZE.y * 0.5, Pallet.CONTAINER_SIZE, colour, false)
	Pallet.container_panels(_art, at, colour)


func _footprint(label: String, footprint: Rect2, height: float, colour: Color) -> void:
	var at := footprint.get_center()
	_block(label, Vector3(at.x, height * 0.5, at.y), Vector3(footprint.size.x, height, footprint.size.y), colour)


func _block(label: String, at: Vector3, size: Vector3, colour: Color, shown := true) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.position = at
	body.collision_layer = 33
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	add_child(body, true)
	if shown:
		_art.box(at, size, colour, Kit.LIGHT)
	return body


func _sign(caption: String, at: Vector3, height: float, yaw := 0.0) -> void:
	var facing := Basis(Vector3.UP, yaw)
	var width := caption.length() * height * 0.69 + 0.22
	_art.box(at - facing.z * 0.036, Vector3(width, height * 1.19, 0.055), _accent.darkened(0.40),
		0.010, facing)
	var tag := Kit.label(caption, height, Kit.IVORY, false, true, false)
	tag.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	tag.alpha_scissor_threshold = 0.24
	tag.position = at + facing.z * 0.012
	tag.rotation.y = yaw
	add_child(tag)
