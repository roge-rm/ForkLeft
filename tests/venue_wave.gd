extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Venues := preload("res://scripts/venue_catalogue.gd")
const JobBoard := preload("res://scripts/job_board.gd")
const Career := preload("res://scripts/career.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Truck := preload("res://scripts/truck.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Pallet := preload("res://scripts/pallet.gd")
const Economy := preload("res://scripts/career_economy.gd")

var _path := "user://venue-wave-%d" % Time.get_ticks_usec()
var _failures := 0
var _game: Dispatch


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var catalogue := _check_boards()
	if _failures == 0:
		await _prove_venues(catalogue)
	for suffix: String in [".cfg", ".options", ".best"]:
		if FileAccess.file_exists(_path + suffix):
			DirAccess.remove_absolute(_path + suffix)
	if _failures == 0:
		print("Venue wave passed: first week, eight job families, physical pickups, portal routes, warehouse maps and manifests.")
	quit(mini(_failures, 1))


func _check_boards() -> Dictionary:
	var catalogue := {}
	for seed_value: int in [17, 651, 8801, 97321]:
		var seen := {}
		var recent := []
		var opening_sites := {}
		var first_visits := {}
		for day: int in range(1, 29):
			var fleet := [Truck.STARTER]
			if day >= Contracts.REACH_DAY:
				fleet.append(Truck.REACH)
			if day >= Contracts.STAND_UP_DAY:
				fleet.append(Truck.STAND_UP)
			var board := JobBoard.generate(day, seed_value, fleet, false, seen, recent)
			var playable := 0
			for offer: Dictionary in board.values():
				var site := JobBoard.site_of(offer)
				if Contracts.equipment_requirement(offer, Truck.STARTER).is_empty():
					playable += 1
					if day <= 7:
						opening_sites[site] = true
				if site not in Venues.FIRST_WAVE:
					continue
				if not first_visits.has(site):
					first_visits[site] = day
				if not catalogue.has(offer.family):
					catalogue[offer.family] = offer.duplicate(true)
				_check_approach(offer)
			_expect(playable >= 3 and board.size() == 5, "Day %d gives the Mini three fresh choices" % day)
			if day == Contracts.REACH_DAY or day == Contracts.STAND_UP_DAY:
				var family := "freezer_reserve" if day == Contracts.REACH_DAY else "outbound_manifest"
				_expect(board.values().any(func(offer: Dictionary) -> bool: return offer.family == family),
					"New specialist job appears as its truck reaches the dealer")
		_expect(opening_sites.size() == 5 and first_visits == {
			Venues.PINE: 2, Venues.RIVERBEND: 3, Venues.NORTHLINE: 7, Venues.FOUNDRY: 8,
		}, "The first week can be spent across at least four Mini-friendly venues")
		_expect(seen.size() == 140, "Every displayed job gets a distinct signature")
	_expect(catalogue.size() == 8, "All four sites have two distinct generated families")
	return catalogue


func _check_approach(offer: Dictionary) -> void:
	var site: String = offer.venue
	var blocks := Venues.obstacles(site)
	var centre: float = Venues.SITES[site].x
	for pickup: bool in [true, false]:
		for pad: Vector3 in (offer.pickups if pickup else offer.drops):
			_expect(Venues.contains_freight(site, pad), "Stock starts and finishes on site")
			if pickup and offer.get("venue_shelves", false):
				continue
			var width := 1.29 if offer.get("cargo_kind") == "bundle" else 0.56
			var footprint := Rect2(pad.x - centre - width, pad.z - 0.46, width * 2.0, 0.92)
			_expect(not blocks.any(func(block: Rect2) -> bool: return block.intersects(footprint)),
				"%s has a clear working pad at %s" % [offer.family, pad])


func _prove_venues(catalogue: Dictionary) -> void:
	var board := {}
	var seen := {}
	var samples := ["produce_sort", "long_bundles", "freezer_reserve", "freight_transfer", "outbound_manifest"]
	for family: String in samples:
		var offer: Dictionary = catalogue[family]
		Economy.price_offer(offer)
		board[offer.id] = offer
		seen[offer.signature] = true
	var save := ConfigFile.new()
	save.set_value("career", "state", {"day": Contracts.STAND_UP_DAY, "cash": 2500, "accepted": "",
		"offers": board.keys(), "receipts": [], "invoice_pending": false,
		"board_version": JobBoard.VERSION, "board_seed": 312, "board": board, "seen_jobs": seen,
		"invoice_shift": {}, "recent_jobs": [], "economy_version": Economy.VERSION})
	_expect(save.save(_path + ".cfg") == OK, "Fixture can store generated venues")
	root.size = Vector2i(960, 432)
	_game = Main.instantiate() as Dispatch
	_game.career_path = _path + ".cfg"
	_game.options_path = _path + ".options"
	_game.best_path = _path + ".best"
	root.add_child(_game)
	await _steps(8)
	_expect(_game.career.error == OK, "The generated venue save opens")
	if _game.career.error != OK:
		return
	for family: String in samples:
		var offer: Dictionary = catalogue[family]
		_game.select_contract(offer.id)
		await _steps(6)
		_expect(_game.shift.contract == offer and _game.work_venue.venue == offer.venue and not _game.warehouse.visible,
			"Dispatch previews %s in its own scene" % offer.venue)
		_expect(_game.hud._site_plan._centre_x == Venues.SITES[offer.venue].x, "The map is centred on the selected site")
		if _game.work_venue != null:
			_validate_geometry(offer)

	_game.select_contract(catalogue.produce_sort.id)
	await _steps(6)
	# Start the venue without consuming the shared fixture's booking.
	_game._reset_job(_game.job_index, true)
	await _steps(25)
	_expect(_game.truck.grounded and _game.shift._written_off.is_empty(), "Mini is supported and freight stays viable at Pine")
	await _lift_floor()
	await _pine_crossing()
	_game._reset_job(_game.job_index, false)

	_game.select_contract(catalogue.freezer_reserve.id)
	await _steps(7)
	_expect(_game.career.quote(catalogue.freezer_reserve.id).truck == Truck.REACH, "Reserve work quotes the Reach")
	_game._reset_job(_game.job_index, true)
	_game.truck.apply_profile(Truck.REACH)
	await _cross_airlock()
	await _lift_reserve()
	_game._reset_job(_game.job_index, false)

	var manifest: Dictionary = catalogue.outbound_manifest
	_game.select_contract(manifest.id)
	await _steps(7)
	var quote := _game.career.quote(manifest.id)
	_expect(quote.truck == Truck.STAND_UP and quote.rental == Economy.STOCK[Truck.STAND_UP][2],
		"Foundry specialist books a Stand-up rental")
	_game.start_or_restart()
	await _steps(18)
	_expect(_game.phase == Dispatch.Phase.RUNNING and _game.truck.profile_index == Truck.STAND_UP,
		"Career booking spawns the correct truck at the Foundry")
	await _foundry_manifest(manifest)
	_game.queue_free()
	await process_frame


func _validate_geometry(offer: Dictionary) -> void:
	if offer.family == "long_bundles":
		var load := _game.shift.loads[0]
		_expect(is_equal_approx(load.load_footprint().x, 2.55) and is_equal_approx(load._cargo_shape.shape.size.x, 2.55), "The long stock uses its actual collision width")
		var bay: Vector3 = offer.drops[0]
		Delivery.reset_body(load, bay + Vector3(0.5, 0.002, 0), true)
		_expect(not Delivery.is_ready(load, _game.mast, bay, _game.shift.bay_half()), "An overhanging bundle does not count")
		Delivery.reset_body(load, bay + Vector3.UP * 0.002, true)
		_expect(Delivery.is_ready(load, _game.mast, bay, _game.shift.bay_half()), "The marked bay has room for both ends")
	elif offer.venue == Venues.NORTHLINE:
		for door: Vector2 in Venues.AIRLOCK_DOORS:
			var at := Venues.world(offer.venue, Vector3(door.x, 1.2, door.y))
			_expect(_ray(at + Vector3.FORWARD, at + Vector3.BACK).is_empty(), "Airlock doors are open at drive height")
			var blocked := at + Vector3.RIGHT * 2.6
			_expect(not _ray(blocked + Vector3.FORWARD, blocked + Vector3.BACK).is_empty(), "The partition forces the offset route")
	elif offer.venue == Venues.FOUNDRY:
		for trailer: Vector3 in Venues.TRAILERS:
			var at := Venues.world(offer.venue, Vector3(trailer.x, 1.6, Venues.TRAILER_MOUTH))
			_expect(_ray(at + Vector3.FORWARD, at + Vector3.BACK).is_empty(), "Trailer door is open at drive height")
			at.y = trailer.z + 0.1
			_expect(not _ray(at + Vector3.FORWARD, at + Vector3.BACK).is_empty(), "Trailer has its own height limit")


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _lift_floor() -> void:
	var load := _game.shift.loads[0]
	var pad: Vector3 = _game.shift.contract.pickups[0]
	# Approach the inbound row from the door side.
	var truck := _game.truck
	Delivery.reset_body(truck, pad + Vector3(0, 0.407, 2.25), false)
	for frame: int in 280:
		if truck.position.z - pad.z < 1.31:
			break
		_game.controls.drive = 0.28
		await physics_frame
	_game.controls.drive = 0.0
	_game.controls.brake = true
	await _steps(35)
	_game.controls.lift = 1.0
	await _steps(43)
	_game.controls.lift = 0.0
	_expect(load.tine_truck == truck and load.position.y > 0.10 and not load.cargo_damaged, "The Mini lifts a produce pallet")


func _pine_crossing() -> void:
	var line := Venues.world(Venues.PINE, Vector3(0, 0.407, 5.8))
	Delivery.reset_body(_game.truck, line, false)
	for frame: int in 1000:
		if absf(_game.work_venue._walker.position.x) < 2.0:
			break
		await physics_frame
	Delivery.reset_body(_game.truck, line + Vector3.FORWARD * 1.8, false)
	await _steps(4)
	_expect(_game._crossing_wait, "An active pedestrian crossing warns the driver")


func _cross_airlock() -> void:
	var truck := _game.truck
	var drive = _game.controls
	var near: Vector2 = Venues.AIRLOCK_DOORS[0]
	var far: Vector2 = Venues.AIRLOCK_DOORS[1]
	var toward := (far - near).normalized()
	var at := near - toward * 2.9
	var heading := atan2(-toward.x, -toward.y)
	_game.mast.reset()
	Delivery.reset_body(truck, Venues.world(Venues.NORTHLINE, Vector3(at.x, 0.437, at.y)), false, heading)
	drive.brake = false
	drive.drive = 0.41
	for frame: int in 1400:
		if truck.position.z > far.y + 2.0:
			break
		await physics_frame
	drive.drive = 0.0
	drive.brake = true
	_expect(truck.position.z > far.y + 2.0 and truck.grounded and not truck.is_tipped(),
		"The Reach clears both offset airlock doors on the diagonal (%s)" % truck.position)


func _lift_reserve() -> void:
	var pad: Vector3 = _game.shift.contract.pickups[0]
	var load := _game.shift.loads[0]
	var mast = _game.mast
	var drive = _game.controls
	Delivery.reset_body(_game.truck, pad * Vector3(1, 0, 1) + Vector3(0, 0.437, 2.70), false)
	drive.brake = true
	await _steps(28)
	_expect(absf(load.position.y - pad.y) < 0.025 and not load.cargo_damaged, "Reserve pallet rests on its allocated shelf")
	drive.lift = 1.0
	for frame: int in 510:
		if mast.tine_tips()[0].y >= pad.y + 0.065:
			break
		await physics_frame
	drive.lift = 0.0
	drive.brake = false
	drive.drive = 0.22
	for frame: int in 240:
		if mast.tine_tips()[0].z < pad.z + 0.82:
			break
		await physics_frame
	drive.drive = 0.0
	drive.brake = true
	await _steps(15)
	drive.reach = 1.0
	await _steps(130)
	drive.reach = 0.0
	drive.lift = 0.45
	await _steps(55)
	drive.lift = 0.0
	_expect(load.tine_truck == _game.truck and load.position.y > pad.y + 0.08 and not load.cargo_damaged,
		"Reach lifts the deep reserve shelf pallet (%s, fork %s)" % [load.position, mast.tine_tips()[0]])
	drive.reach = -1.0
	await _steps(130)
	drive.reach = 0.0
	_expect(load.position.z > pad.z + 0.35 and load.tine_truck == _game.truck,
		"Retracting the mast draws the load out of the rack")


func _foundry_manifest(offer: Dictionary) -> void:
	var controls = _game.controls
	var truck := _game.truck
	var bay: Vector3 = offer.drops[0]
	Delivery.reset_body(truck, Vector3(bay.x, 0.407, -3.25), false)
	for frame: int in 570:
		if truck.position.z < -8.0:
			break
		controls.drive = 0.34
		await physics_frame
	controls.drive = 0.0
	controls.brake = true
	await _steps(20)
	_expect(truck.position.z < -8.0 and truck.grounded and not truck.is_tipped(), "Stand-up physically drives through the narrow door")
	for index: int in offer.pickups.size():
		var load := _game.shift.loads[index]
		Delivery.reset_body(load, offer.drops[index] + Vector3.UP * 0.002, false)
	var check_in := Venues.check_in(offer).get_center()
	Delivery.reset_body(truck, Vector3(check_in.x, 0.407, check_in.y), false)
	controls.parking_brake = true
	await _steps(40)
	for index: int in offer.pickups.size():
		_expect(_game.shift.next_stamp() == index and _game._can_stamp(), "Only the next trailer position is ready to stamp")
		_game._start_dock_stamp()
		await _steps(6)
		_expect(_game.camera_rig.camera.global_position.distance_to(Venues.check_in_desk(offer)) < 5.0,
			"Check-in camera frames the Foundry desk")
		await _steps(150)
	_expect(_game.shift.delivered == offer.pickups.size() and _game.career.pending_invoice().delivered == offer.pickups.size(),
		"Ordered deliveries and Foundry stamps settle through Career")


func _steps(count: int) -> void:
	for frame: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
