extends Node3D

## Physical props and site responses for a single booked campaign job.
const Kit := preload("res://art/kit/service_kit.gd")
const Pallet := preload("res://scripts/pallet.gd")
const Cargo := preload("res://scenes/pallet.tscn")
const Shift := preload("res://scripts/paid_shift.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Aisle := preload("res://scripts/aisle_block.gd")
const Truck := preload("res://scripts/truck.gd")
const Board := preload("res://scripts/job_board.gd")
const Venues := preload("res://scripts/venue_catalogue.gd")
const Contracts := preload("res://scripts/contracts.gd")
const SIGNS := {
	"cedar": ["CEDAR", "DISPATCH", Color("34507A")],
	"juniper": ["JUNIPER", "GATE", Color("9D5428")],
	"alder": ["ALDER", "PRESS", Color("285842")],
	"pine": ["PINE", "COOLER", Color("46784D")],
	"riverbend": ["RIVERBEND", "PICKUP", Color("995826")],
	"northline": ["NORTHLINE", "AIRLOCK", Color("367DA8")],
	"foundry": ["FOUNDRY", "TRAILER", Color("873348")],
	"willow": ["WILLOW", "MILL", Color("616A34")],
	"meridian": ["MERIDIAN", "LINE", Color("19796F")],
	"port_mason": ["PORT MASON", "GATE", Color("266680")],
	"granite": ["GRANITE", "CRANE", Color("90592A")],
	"redstone": ["REDSTONE", "INSPECTION", Color("9D3528")],
}

var _game: Node
var _job: Dictionary
var _shift: Shift
var _site: String
var _last := -1
var _done := false
var _van: StaticBody3D
var _shutter: Node3D
var _counter: Label3D
var _signal: Node3D
var _motor: Node3D
var _blockers: Array[Pallet] = []
var _work_left := 0.0
var _doors: Array[Node3D] = []
var _total := 0
var _activity: Node3D
var _moving: Tween


func setup(game: Node, job: Dictionary) -> void:
	_game = game
	_job = job
	_shift = game.shift
	_site = Board.site_of(job)
	if job.mission == 52:
		_shift.partner = game.holt
		game.holt.pause = 0.0
	for at: Vector3 in job.get("blockers", []):
		_loose_stock(at)
	if job.has("cover"):
		_loose_stock(job.cover, true)
	if job.has("spill"):
		Aisle.build(self, {"at": job.spill, "size": Vector2(job.get("spill_width", 3.6), 1.2), "kind": "spill"})
	if job.has("displaced"):
		_loose_stock(job.displaced, false, true)
	if job.mission in [1, 60]:
		_waiting_van()
	_order_board()
	_site_activity()
	if _site == "port_mason":
		_port()
	elif _site == "northline":
		for entry: Vector2 in Venues.AIRLOCK_DOORS:
			_roll_door(Vector3(Venues.SITES[_site].x + entry.x, 2.78, entry.y), Venues.AIRLOCK_WIDTH)
	elif _site == "foundry":
		for door: Vector3 in Venues.TRAILERS:
			_roll_door(Vector3(Venues.SITES[_site].x + door.x, door.z, Venues.TRAILER_MOUTH), door.y)
	if job.kind == "Production":
		_motor = _rollers()
	_update_count()


func _loose_stock(at: Vector3, container := false, casting := false) -> void:
	var stock := Cargo.instantiate() as Pallet
	stock.mass = 2250 if container else 190
	if container:
		stock.cargo_kind = "container"
	if casting:
		stock.cargo_kind = "casting"
		stock.mass = 1270
	stock.cargo_colour = Kit.IVORY_DARK
	add_child(stock)
	Delivery.reset_body(stock, at + Vector3.UP * 0.003, false)
	_blockers.append(stock)


func _order_board() -> void:
	var site: Array = SIGNS[_site]
	var at: Vector3 = _job.drops[0]
	var x: float = Venues.SITES[_site].x if Venues.SITES.has(_site) else {
		"cedar": 0.0, "juniper": 30.0, "alder": Contracts.SHOP_X, "willow": Contracts.TIMBER_X}[_site]
	var z := 15.6
	if Venues.SITES.has(_site):
		z = Venues.extent(_site).y * 0.5 - 0.45
	elif _site == "cedar":
		z = 10.65 if at.z > 0 else 14.65
	else:
		z = 10.4
	if _site == "port_mason":
		z = 30.5
	elif _site == "alder":
		z = 9.0
	elif _site == "meridian":
		z = 19.45
	var board := Node3D.new()
	add_child(board)
	board.position = Vector3(x, 2.86 if _site == "alder" else 3.85, z if at.z > 0 else -z)
	if at.z > 0:
		board.rotation.y = PI
	var art := Kit.Builder.new()
	art.box(Vector3.ZERO, Vector3(5.2, 1.1, 0.14), site[2], Kit.MEDIUM)
	art.box(Vector3(0,-0.49,0.08), Vector3(5.1, 0.06, 0.02), Kit.ENAMEL)
	for side: int in [-1, 1]:
		if _site in ["juniper", "riverbend", "willow", "port_mason", "granite"]:
			art.box(Vector3(side * 2.4, -1.95, -0.1), Vector3(0.10, 3.9, 0.10), Kit.MAST)
		else:
			art.box(Vector3(side * 2.4, 1.50, -0.1), Vector3(0.035, 3.0, 0.035), Kit.STEEL)
	art.build(board, "DispatchBoard")
	var sign := Kit.label(site[0], 0.38, Kit.IVORY, false, true, false)
	board.add_child(sign)
	sign.position = Vector3(0, 0.22, 0.08)
	_counter = Kit.label("", 0.265, Kit.IVORY, false, true, false)
	board.add_child(_counter)
	_counter.position = Vector3(0, -0.19, 0.08)
	var light := Kit.Builder.new()
	light.box(Vector3.ZERO, Vector3(0.21, 0.21, 0.06), Color("6bff80"))
	_signal = light.build(board, "Ready")
	_signal.position = Vector3(2.24, 0.0, 0.1)


func _waiting_van() -> void:
	_van = StaticBody3D.new()
	_van.name = "DeliveryVan"
	_van.position = Vector3(0, 0, -12.8)
	if _job.mission == 60:
		_van.position = Vector3(444, 0, 27)
		_van.rotation.y = PI
	add_child(_van)
	var body := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.9, 2.4, 1.98)
	body.shape = box
	body.position.y = 1.2
	_van.add_child(body)
	var art := Kit.Builder.new()
	art.box(Vector3(0.62, 1.38, 0), Vector3(3.68, 2.12, 1.96), Kit.IVORY, Kit.HEAVY)
	art.box(Vector3(-1.83, 0.73, 0), Vector3(1.32, 0.78, 1.93), Kit.INK, Kit.HEAVY)
	art.box(Vector3(-1.67, 1.45, 0), Vector3(1.0, 0.71, 1.84), Kit.INK_DEEP, Kit.HEAVY)
	art.box(Vector3(-1.67, 1.87, 0), Vector3(1.06, 0.15, 1.93), Kit.IVORY, Kit.HEAVY)
	for side: float in [-1.0, 1.0]:
		for x: float in [-1.72, 1.67]:
			var hub := Vector3(x, 0.34, side * 0.94)
			var axle := Basis(Vector3.RIGHT, PI / 2)
			art.cylinder(hub, 0.34, 0.23, Kit.TIRE, 0.0, axle)
			art.cylinder(hub, 0.185, 0.25, Kit.STEEL, 0.0, axle)
		art.box(Vector3(0.62, 1.1, side * 0.99), Vector3(3.68, 0.16, 0.02), Kit.ENAMEL)
	art.box(Vector3(0, 1.39, 1.0), Vector3(1.93, 1.6, 0.03), Kit.INK_DEEP)
	art.build(_van, "CargoVan")
	var door := Kit.Builder.new()
	for i: int in 9:
		door.box(Vector3(0, -i * 0.171, 0), Vector3(1.89, 0.164, 0.04), Kit.STEEL)
	_shutter = door.build(_van, "RollerDoor")
	_shutter.position = Vector3(0, 2.1, 1.04)
	_shutter.scale.y = 0.08
	var number := Kit.label("G1" if _job.mission == 60 else "02", 0.44, Kit.INK, false, true)
	_van.add_child(number)
	number.position = Vector3(1.68, 1.67, 1.03)


func _port() -> void:
	var art := Kit.Builder.new()
	var x: float = Venues.SITES[_site].x
	for offset: float in [-18.0, 10.0]:
		# Between the container rows at -41.9 m and the steel frames at -51.2 m.
		var foot := Vector3(x + offset, -0.2, -46.5)
		for side: int in [-1, 1]:
			art.box(foot + Vector3(side * 5, 9, 0), Vector3(1, 18, 1), Kit.TIP)
		art.box(foot + Vector3(2, 18, 0), Vector3(27, 1.1, 1.5), Kit.TIP)
		art.box(foot + Vector3(5, 16.4, 0), Vector3(2, 2, 2), Kit.IVORY)
		for i: int in range(1 + maxi(0, _job.mission - 56)):
			art.box(foot + Vector3(0, 1.25 + 2.5 * i, 0), Vector3(6, 2.42, 2.5),
				Kit.INK_LIGHT if i % 2 == 0 else Kit.ENAMEL)
	art.build(self, "Quay", false)
	if _job.mission >= 56:
		for stage: int in range(56, _job.mission):
			_build_terminal(stage)


func _rollers() -> Node3D:
	var art := Kit.Builder.new()
	for i: int in 6:
		art.box(Vector3((i - 3) * 0.65, 0, 0), Vector3(0.35, 0.08, 0.09), Kit.ENAMEL)
	var belt := art.build(_counter.get_parent(), "Belt")
	belt.position = Vector3(0, -0.66, 0)
	return belt


func _physics_process(delta: float) -> void:
	if _done or _shift == null:
		return
	_shift.obstruction_prompt = ""
	for blocker: Pallet in _blockers:
		if blocker.container_locked or blocker.tine_contact:
			_shift.obstruction_prompt = "Set plain stock aside"
			break
		if _job.has("displaced") and blocker.position.distance_to(_job.displaced) < 1.0:
			_shift.obstruction_prompt = "Clear the plain casting"
		if _job.has("cover") and blocker.position.distance_to(_job.cover) < 1.0:
			_shift.obstruction_prompt = "Clear the top container"
		if _job.mission == 3 and blocker.position.distance_to(_job.blockers[0]) < 1.3:
			_shift.obstruction_prompt = "Move the plain pallets"
	for door: Node3D in _doors:
		var open := _in_doorway(_game.truck.position, door.position)
		for load: Pallet in _shift.loads:
			open = open or _in_doorway(load.position, door.position)
		door.scale.y = move_toward(door.scale.y, 0.02 if open else 1.0, delta * 2.0)
	if _last != _shift.delivered or _total != _shift.load_count():
		_update_count()
	if _motor != null and _work_left > 0.0:
		_work_left = maxf(0.0, _work_left - delta)
		_motor.position.x = fmod(_work_left, 0.65)
		if _work_left == 0.0:
			_signal.hide()
			if _moving != null:
				_moving.pause()
			_shift.hint("Line stopped · deliver the next load")


func _update_count() -> void:
	var total := _shift.load_count()
	var count := _shift.delivered
	_counter.text = "%s   %d / %d" % [SIGNS[_site][1], count, total]
	if _job.has("interval") and count < total:
		_counter.text += "   ·   %d s" % [(count + 1) * _job.interval]
	_signal.visible = count > 0
	if _motor != null and count > maxi(0, _last):
		for i: int in total:
			if _shift.consume_stock(i):
				_work_left += 40.0
				_shift.hint("Line running · %d s supplied" % ceili(_work_left))
	if _moving != null:
		if count > 0:
			_moving.play()
		else:
			_moving.pause()
	if _activity != null and _moving == null:
		_activity.visible = count > 0
	_last = count
	_total = total


func recover() -> bool:
	var truck: Truck = _game.truck
	var at: Vector3 = _job.start
	var profile: Dictionary = Truck.PROFILES[truck.profile_index]
	at.y = profile.get("ride_height", at.y)
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := BoxShape3D.new()
	shape.size = profile.size + Vector3(0.3, 0.9, 2.4)
	query.shape = shape
	var heading: float = _job.get("heading", 0.0)
	var basis := Basis(Vector3.UP, heading)
	query.transform = Transform3D(basis, at + basis * Vector3(0, 0.4, -0.7))
	query.exclude = [truck.get_rid()]
	query.collision_mask = 2 | 4 | 8 | 16
	if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		return false
	_game.controls.clear_held()
	_game.mast.reset()
	Delivery.reset_body(truck, at, false, heading)
	truck.reset_wheel_pose()
	_game._unstable_for = 0.0
	_shift.hint("Truck returned to start")
	return true


func finish() -> void:
	_done = true
	if _activity != null:
		_activity.show()
		if _moving != null:
			_moving.play()
	_counter.text = "READY"
	if _job.mission >= 56:
		_build_terminal(_job.mission)
	_signal.show()
	if _van != null:
		var sequence := create_tween()
		sequence.tween_property(_shutter, "scale:y", 1.0, 0.48)
		if _departure_clear():
			_van.collision_layer = 0
			var exit_at := _van.position - _van.global_basis.x * 6.5
			sequence.tween_property(_van, "position", exit_at, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _departure_clear() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(12.1, 2.9, 2.8)
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, _van.to_global(Vector3(-3.25, 1.4, 0)))
	query.collision_mask = 2 | 4 | 8 | 16
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _roll_door(at: Vector3, width: float) -> void:
	var curtain := Kit.Builder.new()
	var pitch := at.y / 14.0
	for i: int in 14:
		curtain.box(Vector3(0, -(i + 0.5) * pitch, 0), Vector3(width - 0.15, pitch * 0.98, 0.07),
			Kit.ENAMEL if i == 13 else Kit.IVORY_DARK)
	var door := curtain.build(self, "Shutter")
	door.position = at
	door.scale.y = 0.02
	_doors.append(door)


func _in_doorway(at: Vector3, door: Vector3) -> bool:
	return absf(at.z - door.z) < 6.5 and absf(at.x - door.x) < 4.5


## The east terminal is beyond the rail fence. Rebuild earned stages from the order number.
func _build_terminal(stage: int) -> void:
	var bay := Node3D.new()
	bay.name = "Terminal%d" % stage
	# Leave room for the rail siding and the well cars outside the shed.
	bay.position = Vector3(Venues.SITES[_site].x + 43, 0, -6)
	bay.rotation.y = -PI * 0.5
	add_child(bay)
	var art := Kit.Builder.new()
	match stage:
		56:
			art.box(Vector3.ZERO, Vector3(32, 0.60, 13), Kit.CONCRETE)
			art.box(Vector3(0, 8, 0), Vector3(32, 0.40, 13), Kit.INK_LIGHT)
			art.box(Vector3(0, 4, -6), Vector3(31, 8, 0.3), Kit.WALL)
			for i: int in range(-2, 3):
				for z: int in [-5, 5]:
					art.box(Vector3(i * 7.5, 4, z), Vector3(0.4, 8, 0.4), Kit.INK)
			art.box(Vector3(0, 7.4, 6.4), Vector3(32, 1.4, 0.3), Kit.INK)
			var sign := Kit.label("PORT MASON    /    EAST TERMINAL", 0.91, Kit.IVORY, false, true)
			sign.position = Vector3(0, 7.4, 6.6)
			bay.add_child(sign)
		57:
			for x: float in [-11.0, -4.0]:
				art.box(Vector3(x, 2.6, -0.3), Vector3(4, 5, 3), Color("336663"))
				art.box(Vector3(x, 2.8, 1.23), Vector3(3, 1.5, 0.15), Kit.INK_DEEP)
				art.box(Vector3(x, 4.75, 1.23), Vector3(3, 0.15, 0.15), Kit.TIP)
			art.box(Vector3(-7.5, 1.4, 3.5), Vector3(14, 0.4, 1.4), Kit.STEEL)
			for i: int in 14:
				art.cylinder(Vector3(-14 + i, 1.66, 3.5), 0.16, 1.36, Kit.MAST, 0.0, Basis(Vector3.RIGHT, PI * 0.5))
			var crates := Kit.Builder.new()
			for i: int in 6:
				crates.box(Vector3(-14 + i * 2, 2.25, 3.5), Vector3(1.2, 0.9, 1), Kit.CARTON)
			var moving := crates.build(bay, "Conveyor")
			moving.create_tween().set_loops().tween_property(moving, "position:x", 2.0, 2.0).from(0.0)
		58:
			for x: int in [1, 7, 13]:
				art.box(Vector3(x, 3.25, 2), Vector3(0.23, 6, 0.23), Kit.INK)
			for y: int in [1, 3, 5]:
				art.box(Vector3(7, y, 1), Vector3(12, 0.16, 2), Kit.TIP)
				for x: int in range(2, 14, 2):
					art.box(Vector3(x, y + 0.73, 1), Vector3(1.65, 1.3, 1.62), Kit.CARTON)
					art.box(Vector3(x, y + 0.73, 1.82), Vector3(0.23, 1.3, 0.04), Kit.TAPE)
		59:
			for x: int in [18, 24]:
				for y: int in [0, 1]:
					Pallet.container_panels(art, Vector3(x, 2.59 * y, 0), Kit.INK if y == 0 else Kit.ENAMEL)
		60:
			for x: int in range(-14, 15, 2):
				art.box(Vector3(x, 8.42, 6), Vector3(0.35, 0.44, 0.35), Kit.ENAMEL)
			var banner := Kit.label("OPEN", 1.55, Kit.ENAMEL, false, true, false)
			banner.position = Vector3(0, 10.6, 6.6)
			bay.add_child(banner)
	art.build(bay, "Structure", false)


## Site changes stay on existing equipment or beyond the fence.
func _site_activity() -> void:
	var art := Kit.Builder.new()
	var at := Vector3.ZERO
	var stroke := Vector3.ZERO
	match _site:
		"alder":
			at = Vector3(Contracts.SHOP_X, 1.44, -6.11)
			for x: float in Contracts.SHOP_LANES:
				art.box(Vector3(x, 0, 0), Vector3(1.14, 0.14, 0.68), Kit.ENAMEL, Kit.LIGHT)
			stroke = Vector3.DOWN * 0.51
		"juniper":
			at = Vector3(30, 2.6, -11.02)
			for side: float in [-1.0, 1.0]:
				art.cylinder(Vector3(side * 2.45, 0, 0), 0.11, 0.22, Color("79f38a"))
		"riverbend":
			at = Vector3(Venues.SITES[_site].x + 8.55, 1.55, 0.23)
			for i: int in 5:
				art.box(Vector3(0, 0.15 * i, 0), Vector3(2.25, 0.13, 3.45), Kit.PINE)
			for z: float in [-0.9, 0.9]:
				art.box(Vector3(0, 0.30, z), Vector3(2.28, 0.78, 0.1), Kit.INK)
		"pine":
			at = Vector3(Venues.SITES[_site].x, 2.55, -14.78)
			for i: int in range(-1, 2):
				art.box(Vector3(i * 6.15, 0, 0), Vector3(2.3, 0.14, 0.1), Color("95e992"))
		"willow":
			at = Vector3(Contracts.TIMBER_X - 10.65, 0.9, 3.8)
			var rollers := Kit.Builder.new()
			rollers.box(Vector3(0, -0.46, -1.6), Vector3(0.9, 0.82, 7.65), Kit.MAST)
			rollers.build(self, "MillFeed").position = at
			for i: int in 4:
				art.box(Vector3(0, 0.13 * i, 0), Vector3(0.65, 0.12, 4.2), Kit.PINE)
			stroke = Vector3.FORWARD * 3.0
		"granite":
			at = Vector3(Venues.SITES[_site].x + 1.1, 3.7, -0.25)
			art.box(Vector3.ZERO, Vector3(3.6, 0.47, 1.2), Kit.CONCRETE)
			for x: float in [-1.3, 1.3]:
				art.box(Vector3(x, 0.41, 0), Vector3(0.05, 0.49, 0.05), Kit.MAST)
			art.box(Vector3(0, 0.68, 0), Vector3(2.72, 0.12, 0.1), Kit.TIP)
		"meridian":
			at = Vector3(Venues.SITES[_site].x - 10.0, 1.43, 0.59)
			for i: int in 36:
				art.cylinder(Vector3(i * 0.40, 0, 0), 0.09, 0.36, Color("306d4a"), 0.0, Basis.IDENTITY, 8)
				art.cylinder(Vector3(i * 0.40, 0.21, 0), 0.05, 0.08, Kit.ENAMEL, 0.0, Basis.IDENTITY, 8)
			stroke = Vector3.RIGHT * 0.8
		"redstone":
			at = Vector3(Venues.SITES[_site].x, 0, -33.5)
			for i: int in 5:
				var pos := Vector3(i * 4 - 10, 1.2, 0)
				art.box(pos, Vector3(3.95, 0.37, 2.12), Kit.MAST)
				for x: int in [-1, 1]:
					art.cylinder(pos + Vector3(x, -0.71, 0), 0.65, 1.83, Kit.TIRE, 0.0, Basis(Vector3.RIGHT, PI / 2))
				art.cylinder(pos + Vector3.UP * 1.2, 1.0, 1.65, Kit.STEEL, 0.0, Basis(Vector3.RIGHT, PI / 2))
				art.cylinder(pos + Vector3.UP * 1.2, 0.43, 1.7, Kit.INK_DEEP, 0.0, Basis(Vector3.RIGHT, PI / 2))
			stroke = Vector3.RIGHT * 12
		_:
			return
	_activity = art.build(self, "Work", false)
	_activity.position = at
	if not stroke.is_zero_approx():
		_moving = _activity.create_tween().set_loops()
		var seconds := maxf(1.0, stroke.length() / 2.0)
		_moving.tween_property(_activity, "position", at + stroke, seconds).from(at)
		if _site != "meridian":
			_moving.tween_property(_activity, "position", at, seconds)
