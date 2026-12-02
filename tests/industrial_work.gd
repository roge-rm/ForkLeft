extends SceneTree

const Truck := preload("res://scripts/truck.gd")
const Pallet := preload("res://scripts/pallet.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Drive := preload("res://scripts/drive_input.gd")
const TRUCK := preload("res://scenes/truck.tscn")
const STOCK := preload("res://scenes/pallet.tscn")
const Dispatch := preload("res://scripts/dispatch.gd")
const Main := preload("res://scenes/main.tscn")
const JobBoard := preload("res://scripts/job_board.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Economy := preload("res://scripts/career_economy.gd")
const Career := preload("res://scripts/career.gd")
const Venues := preload("res://scripts/venue_catalogue.gd")
const WorkVenue := preload("res://scripts/work_venue.gd")
const LATE_SITES := [Venues.GRANITE, Venues.MERIDIAN, Venues.REDSTONE, Venues.PORT_MASON]
const FAMILIES := {
	"glass_thresholds": Contracts.MERIDIAN_DAY,
	"rail_shed_skids": Contracts.PORT_SKIDS_DAY,
	"precast_sort": Contracts.GRANITE_DAY,
	"crane_sequence": Contracts.GRANITE_DAY + 1,
	"coil_cradles": Contracts.INDUSTRIAL_DAY,
	"machine_clearance": Contracts.INDUSTRIAL_DAY + 1,
	"heavy_castings": Contracts.INDUSTRIAL_DAY + 2,
	"empty_inspection": Contracts.HANDLER_DAY,
	"empty_stack": Contracts.HANDLER_DAY + 1,
}

var _yard: Node3D
var _truck: Truck
var _drive: Drive
var _mast: Node3D
var _failures := 0
var _path := "user://industrial-work-%d" % Time.get_ticks_usec()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(960, 540)
	if "--prototype" not in OS.get_cmdline_user_args():
		var samples := _check_boards()
		if _failures == 0:
			await _check_dispatch(samples)
	_yard = Node3D.new()
	_drive = Drive.new()
	_drive.name = "DriveInput"
	_drive.size = Vector2(960, 480)
	_drive.sound_enabled = false
	_truck = TRUCK.instantiate()
	_yard.add_child(_truck)
	_yard.add_child(_drive)
	root.add_child(_yard)
	_mast = _truck.mast
	_support(Vector3(0, -0.15, 0), Vector3(90, 0.30, 90))
	await _heavy_turn()
	await _container_transfer()
	if "--prototype" not in OS.get_cmdline_user_args() and _failures == 0:
		await _port_inspection()
	_yard.queue_free()
	await process_frame
	if _failures == 0:
		print("Industrial work passed: generated offers, dealer, venues, loaded turn, set-down, twistlocks and empty container stack.")
	for suffix: String in [".cfg", ".options", ".best"]:
		if FileAccess.file_exists(_path + suffix):
			DirAccess.remove_absolute(_path + suffix)
	quit(mini(1, _failures))


func _check_boards() -> Dictionary:
	var samples := {}
	var all_families := {}
	for seed_value: int in [3127, 92587]:
		var seen := {}
		var recent := []
		for day: int in range(1, 49):
			var fleet := [Truck.STARTER, Truck.ROUGH_NIMBLE, Truck.ROUGH_HEAVY]
			if day >= Contracts.INDUSTRIAL_DAY:
				fleet.append(Truck.INDUSTRIAL)
			if day >= Contracts.HANDLER_DAY:
				fleet.append(Truck.HANDLER)
			var board := JobBoard.generate(day, seed_value, fleet, false, seen, recent)
			var mini_jobs := 0
			for offer: Dictionary in board.values():
				if Contracts.equipment_requirement(offer, Truck.STARTER).is_empty():
					mini_jobs += 1
				if offer.get("venue", "") not in LATE_SITES:
					continue
				all_families[offer.family] = true
				_check_pads(offer)
				if not samples.has(offer.family):
					Economy.price_offer(offer)
					samples[offer.family] = offer
				var required: int = offer.get("truck_required", Truck.STARTER)
				_expect(Contracts.equipment_requirement(offer, required).is_empty(), "Offered truck can handle " + offer.family)
			_expect(board.size() == 5 and mini_jobs >= 3, "New offers keep three starter choices")
			for family: String in FAMILIES:
				if day == FAMILIES[family] and family != "glass_thresholds":
					_expect(board.values().any(func(offer: Dictionary) -> bool: return offer.family == family),
						"Opening shift appears on Day %d for %s" % [day, family])
		_expect(seen.size() == 240, "No generated route repeats")
	_expect(all_families.size() == 10, "The four worksites offer all ten families")
	_expect(Truck.rated_capacity(Truck.INDUSTRIAL, 0.60) == 7500 \
		and Truck.rated_capacity(Truck.INDUSTRIAL, 0.91) == 4700, "Capacity falls for longer load centres")
	_expect(not Contracts.equipment_requirement(Contracts.RECEIVING, Truck.INDUSTRIAL).is_empty(),
		"Standard pallets cannot book a truck with wide industrial forks")
	return samples


func _check_pads(offer: Dictionary) -> void:
	var site: String = offer.venue
	var centre: float = Venues.SITES[site].x
	var half: Vector2 = offer.get("bay_half", Vector2(0.72, 0.64))
	for location: Vector3 in offer.pickups + offer.drops:
		_expect(Venues.contains_freight(site, location), "Freight stays within " + site)
		var pad := Rect2(Vector2(location.x - centre, location.z) - half, half * 2.0)
		_expect(not Venues.obstacles(site).any(func(block: Rect2) -> bool: return block.intersects(pad)),
			"Marked pad is clear of structures in " + site)


func _check_dispatch(samples: Dictionary) -> void:
	var board := {}
	var seen := {}
	for family: String in ["crane_sequence", "glass_thresholds", "coil_cradles", "empty_inspection", "empty_stack"]:
		var offer: Dictionary = samples[family]
		board[offer.id] = offer
		seen[offer.signature] = true
	var save := ConfigFile.new()
	save.set_value("career", "state", {"day": Contracts.HANDLER_DAY + 1, "cash": 232000, "accepted": "",
		"offers": board.keys(), "receipts": [], "invoice_pending": false, "board_version": JobBoard.VERSION,
		"board_seed": 3127, "board": board, "seen_jobs": seen, "invoice_shift": {}, "recent_jobs": [],
		"economy_version": Economy.VERSION})
	_expect(save.save(_path + ".cfg") == OK, "Industrial career fixture saves")
	var game := Main.instantiate() as Dispatch
	game.career_path = _path + ".cfg"
	game.options_path = _path + ".options"
	game.best_path = _path + ".best"
	root.add_child(game)
	await _frames(12)
	_expect(game.career.error == OK, "Career fixture opens through Dispatch")
	if game.career.error != OK:
		game.queue_free()
		return
	for family: String in ["crane_sequence", "glass_thresholds", "coil_cradles", "empty_inspection", "empty_stack"]:
		var offer: Dictionary = samples[family]
		game.select_contract(offer.id)
		await _frames(8)
		_expect(game.work_venue != null and game.work_venue.venue == offer.venue and game.shift.contract.id == offer.id,
			"Dispatch loads the live %s scene" % offer.venue)
		_expect(game.hud._site_plan._width == Venues.extent(offer.venue).x, "The map fits the larger site")
		if game.work_venue == null:
			continue
		var quote := game.career.quote(offer.id)
		_expect(not quote.is_empty() and quote.net > 0 and offer.loss >= 0, "Job has payable, non-negative terms")
		if family == "crane_sequence" or family == "empty_stack":
			for drop: Vector3 in offer.drops:
				var side := 1.34 if family == "crane_sequence" else 2.93
				var top := drop + Vector3(side, 0.24 if family == "crane_sequence" else 0.0, 0)
				var probe := PhysicsRayQueryParameters3D.create(top + Vector3.UP * 0.2, top - Vector3.UP * 0.06, 1)
				var hit := game.get_world_3d().direct_space_state.intersect_ray(probe)
				_expect(not hit.is_empty() and absf(hit.position.y - top.y) < 0.02, "Marked support has matching collision")
		if family == "glass_thresholds":
			var at := Venues.world(offer.venue, Venues.MERIDIAN_PLATES[0])
			var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN, 1)
			var hit := game.get_world_3d().direct_space_state.intersect_ray(ray)
			_expect(not hit.is_empty() and hit.position.y > 0.03 and game.shift.loads[0].damage_speed == 0.95,
				"Glass freight and raised dock plates are both live")
			var glass := game.shift.loads[0]
			Delivery.reset_body(glass, glass.position + Vector3.UP * 0.65, false)
			await _frames(40)
			game.shift._record_losses(0.0)
			_expect(glass.cargo_damaged and game.shift._written_off.size() == 1,
				"A dropped glass load is written off")
	_expect(game.hud._specialist_offers[Truck.INDUSTRIAL].visible and game.hud._specialist_offers[Truck.HANDLER].visible,
		"Both specialist purchases are offered")
	var invoice_on := samples.empty_stack as Dictionary
	var balance := game.career.cash()
	var rental := game.career.quote(invoice_on.id)
	_expect(rental.get("truck") == Truck.HANDLER and rental.get("rental") == 1950, "Stack work quotes a handler rental")
	game.start_or_restart()
	await _frames(30)
	_expect(game.phase == Dispatch.Phase.RUNNING and game.truck.profile_index == Truck.HANDLER \
		and game.mast.spreader != null and game.career.cash() == balance - 1950, "Booking activates the handler and charges once")
	var restored := Career.new(_path + ".cfg")
	_expect(restored.error == OK and restored.accepted() == invoice_on.id and restored.quote(invoice_on.id) == rental,
		"Saved booking restores the machine and its terms")
	game.queue_free()
	await process_frame
	game = Main.instantiate() as Dispatch
	game.career_path = _path + ".cfg"
	game.options_path = _path + ".options"
	game.best_path = _path + ".best"
	root.add_child(game)
	await _frames(8)
	game.start_or_restart()
	await _frames(22)
	_expect(game.phase == Dispatch.Phase.RUNNING and game.truck.profile_index == Truck.HANDLER \
		and game.career.cash() == balance - 1950, "Restart uses the same handler and rental")
	game._clock_out_shift()
	await _frames(3)
	_expect(game.career.acknowledge_invoice() == OK, "Handler rental closes through the invoice")
	var available_cash := game.career.cash()
	_expect(game.career.buy_industrial(Truck.INDUSTRIAL) == OK, "Heavy Diesel can be purchased")
	for id: String in game.career.offers():
		if Contracts.equipment_requirement(game.career.contract_for(id), Truck.STARTER).is_empty():
			_expect(game.career.quote(id).get("truck") == Truck.STARTER, "Light work falls back to the owned Mini")
			break
	_expect(game.career.buy_industrial(Truck.HANDLER) == OK, "Empty Container Handler can be purchased")
	var owned := Career.new(_path + ".cfg")
	_expect(owned.owns(Truck.INDUSTRIAL) and owned.owns(Truck.HANDLER)
		and owned.cash() == available_cash - Economy.price(Truck.INDUSTRIAL) - Economy.price(Truck.HANDLER),
		"Both purchases and their prices survive reopening")
	game.queue_free()
	await process_frame


func _heavy_turn() -> void:
	var load := _freight("coil", 6900.0, Vector3(0, 0.003, -7.0))
	await _start(Truck.INDUSTRIAL, Vector3(0, 0.65, -3.18))
	_drive.brake = false
	_drive.drive = 0.21
	await _frames(140)
	_drive.drive = 0.0
	_drive.brake = true
	await _frames(20)
	_drive.lift = 0.65
	await _frames(82)
	await _frames(22)
	_drive.lift = 0.0
	_expect(load.tine_truck == _truck and load.position.y > 0.12, "Heavy Diesel lifts a 6.9 t coil cradle")
	var heading := _truck.global_basis.z
	_drive.brake = false
	_drive.drive = -0.50
	_drive.steer = 0.53
	await _frames(265)
	_drive.drive = 0.0
	_drive.steer = 0.0
	_drive.brake = true
	await _frames(38)
	_expect(absf(heading.dot(_truck.global_basis.z)) < 0.93 and load.tine_truck == _truck and not _truck.is_tipped(),
		"Heavy Diesel turns with the cradle (%s, %s; yaw %.2f; contact %s)" % [
			_truck.position, load.position, _truck.rotation.y, load.tine_truck == _truck])
	# Trim the mast by hand as the suspension comes back up during set-down.
	for frame: int in 220:
		_level_forks()
		var tips: PackedVector3Array = _mast.tine_tips()
		var top := (tips[0].y + tips[1].y) * 0.5
		_drive.lift = clampf((0.135 - top) * 5.0, -0.65, 0.65)
		await physics_frame
		if load.position.y < 0.012 and load.linear_velocity.length() < 0.04 and absf(top - 0.135) < 0.034:
			break
	_drive.brake = false
	_drive.drive = -0.48
	for frame: int in 200:
		_level_forks()
		var tips: PackedVector3Array = _mast.tine_tips()
		_drive.lift = clampf((0.135 - (tips[0].y + tips[1].y) * 0.5) * 5.0, -0.62, 0.62)
		await physics_frame
		if _mast.pallet_is_clear(load):
			break
	_drive.lift = 0.0
	_drive.tilt = 0.0
	_drive.drive = 0.0
	_drive.brake = true
	await _frames(35)
	_expect(Delivery.is_ready(load, _mast, Vector3(0, 0, -3.8), Vector2(1.84, 1.69)),
		"Coil cradle clears (%s, %s, tips %s, axes %s %s, support %.2f, height %.2f, tilt %.2f)" % [
			_truck.position, load.position, _mast.tine_tips(), _truck.global_basis.y,
			_truck.global_basis.z, _truck.support_margin, _mast.height, _mast.tilt])
	load.queue_free()
	await process_frame


func _level_forks() -> void:
	var tilt := asin(clampf(_truck.global_basis.z.y, -1.0, 1.0)) - _mast.rotation.x
	_drive.tilt = clampf((tilt - _mast.tilt) * 7.0, -0.60, 0.60)


func _container_transfer() -> void:
	var load := _freight("container", 2250.0, Vector3(10, 0.003, -10.0))
	await _start(Truck.HANDLER, Vector3(10, 0.80, -6.27))
	var spreader: Node3D = _mast.spreader
	_mast.height = Pallet.CONTAINER_SIZE.y - 0.06
	_mast._update_shapes()
	await _frames(35)
	# The screen control checks all four corners before taking the load.
	var original := load.position
	Delivery.reset_body(load, original + Vector3.UP * 0.002, false, 0.10)
	await _frames(12)
	_tap_locks()
	await _frames(4)
	_expect(not load.container_locked, "Misaligned corners cannot lock")
	Delivery.reset_body(load, original + Vector3.UP * 0.002, false)
	await _frames(14)
	_tap_locks()
	await _frames(4)
	_expect(load.container_locked and spreader.load_body == load, "Four aligned twistlocks engage")
	_drive.lift = 0.75
	await _frames(73)
	_drive.lift = 0.0
	await _frames(30)
	var lifted := load.position.y
	_expect(lifted > 0.60 and not load.cargo_damaged, "The spreader physically raises the empty box")
	_tap_locks()
	await _frames(3)
	_expect(load.container_locked, "Unlocking in mid-air is denied")
	var heading := _truck.global_basis.z
	_drive.brake = false
	_drive.drive = -0.48
	_drive.steer = 0.54
	await _frames(250)
	_drive.drive = 0.0
	_drive.steer = 0.0
	_drive.brake = true
	await _frames(60)
	_expect(heading.dot(_truck.global_basis.z) < 0.96 and load.container_locked and load.position.y > 0.50,
		"Container stays locked through a loaded reverse turn")
	var target := load.position * Vector3(1, 0, 1)
	_drive.lift = -0.50
	await _frames(109)
	_drive.lift = 0.0
	await _frames(40)
	_tap_locks()
	await _frames(27)
	_expect(not load.container_locked and Delivery.is_ready(load, _mast, target, Vector2(4.0, 2.85)),
		"Container unlocks only after set-down on pavement")
	_mast.reset()
	await _stack_box()


func _port_inspection() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 523
	var contract := {}
	var pickup := Vector3.ZERO
	var bay := Vector3.ZERO
	for attempt: int in 30:
		contract = JobBoard._candidate("empty_inspection", Contracts.HANDLER_DAY, rng)
		for index: int in contract.pickups.size():
			if absf(contract.pickups[index].x - contract.drops[index].x) < 1.1:
				pickup = contract.pickups[index]
				bay = contract.drops[index]
				break
		if pickup != Vector3.ZERO:
			break
	_expect(pickup != Vector3.ZERO, "Generated inspection offers include a clear straight transfer")
	if pickup == Vector3.ZERO:
		return
	var port := WorkVenue.new()
	port.venue = Venues.PORT_MASON
	port.contract = contract
	port.position = Venues.world(port.venue, Vector3.ZERO)
	_yard.add_child(port)
	var load := _freight("container", contract.mass, pickup + Vector3.UP * 0.002)
	var heading := atan2(bay.x - pickup.x, bay.z - pickup.z)
	await _start(Truck.HANDLER, pickup + Basis(Vector3.UP, heading) * Vector3(0, 0.80, 3.73), heading)
	_mast.height = Pallet.CONTAINER_SIZE.y - 0.065
	_mast._update_shapes()
	await _frames(15)
	_tap_locks()
	await _frames(5)
	_expect(load.container_locked, "Port inspection begins at the marked pickup")
	if not load.container_locked:
		return
	_drive.lift = 0.70
	await _frames(47)
	_drive.lift = 0.0
	_drive.brake = false
	_drive.drive = -0.53
	for frame: int in 2400:
		await physics_frame
		if load.position.z >= bay.z - 0.39:
			break
	_drive.drive = 0.0
	_drive.brake = true
	await _frames(55)
	_drive.lift = -0.55
	await _frames(60)
	_drive.lift = 0.0
	await _frames(45)
	_tap_locks()
	await _frames(45)
	_expect(not load.cargo_damaged and Delivery.is_ready(load, _mast, bay, Venues.PORT_TRANSFER_HALF),
		"Handler delivers across the live inspection yard (%s against %s)" % [load.position, bay])
	port.queue_free()
	load.queue_free()


func _stack_box() -> void:
	var at := Vector3(-12.0, 0.0, -9.0)
	var bearing := _support(at + Vector3.UP * Pallet.CONTAINER_SIZE.y * 0.5, Pallet.CONTAINER_SIZE)
	var load := _freight("container", 2250.0, at + Vector3.UP * (Pallet.CONTAINER_SIZE.y + 0.002))
	await _start(Truck.HANDLER, at + Vector3(0, 0.80, 3.73))
	_mast.height = Pallet.CONTAINER_SIZE.y * 2.0 - 0.06
	_mast._update_shapes()
	await _frames(24)
	_tap_locks()
	await _frames(2)
	_expect(load.container_locked, "Stacked box is within the handler's working height")
	_drive.lift = 0.70
	await _frames(51)
	_drive.lift = 0.0
	await _frames(28)
	_expect(load.position.y > Pallet.CONTAINER_SIZE.y + 0.36, "Handler can separate an upper box")
	_drive.lift = -0.55
	await _frames(90)
	_drive.lift = 0.0
	await _frames(37)
	_tap_locks()
	await _frames(27)
	_expect(not load.container_locked and Delivery.is_ready(load, _mast, at + Vector3.UP * Pallet.CONTAINER_SIZE.y,
		Vector2(3.4, 1.6)), "Upper container settles on all four corners and counts after release")
	bearing.queue_free()


func _tap_locks() -> void:
	var event := InputEventScreenTouch.new()
	event.index = 17
	event.position = _drive._regions.locks.get_center()
	event.pressed = true
	_drive._input(event)
	event.pressed = false
	_drive._input(event)
	_drive.brake = true


func _start(profile: int, at: Vector3, heading := 0.0) -> void:
	_truck.apply_profile(profile)
	_mast.reset()
	_drive.clear_held()
	_drive.brake = true
	Delivery.reset_body(_truck, at, false, heading)
	await _frames(45)


func _freight(kind: String, mass: float, at: Vector3) -> Pallet:
	var load := STOCK.instantiate() as Pallet
	load.cargo_kind = kind
	load.load_centre = 0.60
	load.contract_stock = true
	load.mass = mass
	load.position = at
	_yard.add_child(load)
	return load


func _support(at: Vector3, extent: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = extent
	body.add_child(shape)
	_yard.add_child(body)
	return body


func _frames(count: int) -> void:
	for index: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
