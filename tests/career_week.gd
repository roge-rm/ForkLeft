extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Dispatch := preload("res://scripts/dispatch.gd")
const Career := preload("res://scripts/career.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Truck := preload("res://scripts/truck.gd")
const Delivery := preload("res://scripts/delivery.gd")

var _game: Dispatch
var _path := "user://career-week-%d.cfg" % Time.get_ticks_usec()
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(800, 450)
	var options := ConfigFile.new()
	options.set_value("play", "music", false)
	options.set_value("play", "sound", false)
	_expect(options.save(_path + ".options") == OK, "Write isolated test settings")
	await _open(_path)
	var pick := ["morning_receiving", "yard_outbound", "shelf_top_up", "shelf_rotation", "gate_collection"]
	await _week(_path, pick, false)
	await _standing_route(_path)
	await _close()
	await _open(_path + ".loss")
	await _week(_path + ".loss", ["dock_staging", "floor_returns", "gate_collection", "shelf_rotation", "shelf_top_up"], true)
	await _close()
	for path: String in [_path, _path + ".loss", _path + ".options"]:
		DirAccess.remove_absolute(path)
	if _failures == 0:
		print("Career week passed: clean and loss weeks, saved invoices, Cedar's standing offer and physical deliveries.")
	quit(mini(_failures, 1))


func _week(path: String, picks: Array, loss_week: bool) -> void:
	var cash := 0
	var cedar_shifts := 0
	var regular := Contracts.CEDAR_ROUTE.id as String
	for day: int in range(1, 6):
		var id: String = picks[day - 1]
		var data: Dictionary = Contracts.BOOK[id]
		var offers := _game.career.offers()
		var expected_offers := Contracts.offers_for(day)
		if cedar_shifts >= Career.CEDAR_CLEAN_SHIFTS:
			expected_offers.append(regular)
		_expect(_game.career.day() == day and _game.career.cash() == cash
			and offers == expected_offers, "Dispatch loads day %d" % day)
		_expect(_game.hud._standing_offer.visible == (regular in expected_offers),
			"Cedar's offer appears when earned")
		_expect(offers.any(func(offer: String) -> bool:
			return offer in ["morning_receiving", "floor_returns", "dock_staging"]), "Every day has floor work")
		var terms := "$%d max charge" % (data.loss * data.pickups.size())
		_game.hud._contract_buttons[offers.find(id)].pressed.emit()
		await _steps(3)
		_expect(_game.shift.contract.id == id and terms in _game.hud._career_note.text
			and "Mini Electric" in _game.hud._career_note.text, "Preview shows the selected contract, truck and liability")
		var dispatch: Rect2 = _game.hud._dispatch_panel.get_global_rect()
		_expect(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(dispatch), "Dispatch fits the landscape viewport")
		if not data.get("yard", false):
			_expect(_game._contract_props.has_node("RollCage") and _game._contract_props.get_node("RollCage").freeze,
				"The warehouse dispatch preview has parked shift equipment")
		if id == "dock_staging":
			_expect(_game._contract_props.has_node("Barrier"), "The warehouse lane has a movable obstacle")
		_game.hud._action.pressed.emit()
		await _steps(10)
		_expect(_game.phase == Dispatch.Phase.RUNNING and _game.career.accepted() == id
			and _game.truck.profile_index == Truck.STARTER, "Start shift accepts the chosen job in the owned Mini Electric")
		_expect(_game.shift.loads[0].mass <= Truck.PROFILES[Truck.STARTER].capacity
			and is_zero_approx(_game.truck.get_node("Wheels/RearLeft").position.x)
			and not _game.truck.get_node("Wheels/RearRight").visible, "Starter has rated freight and one centred rear wheel")
		if id == "dock_staging":
			var cage: RigidBody3D = _game._contract_props.get_node("RollCage")
			var parked_at := cage.position
			cage.apply_central_impulse(Vector3.FORWARD * 120.0)
			await _steps(30)
			_expect(not cage.freeze and cage.position.distance_to(parked_at) > 0.1,
				"The staging roll cage is movable during the shift")
		var total: int = data.pickups.size()
		var pay: int = total * data.rate + data.bonus_cap
		if not loss_week and day == 2:
			await _yard_delivery()
			var clock := _game.elapsed
			_game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
			await _steps(15)
			_expect(paused and is_equal_approx(clock, _game.elapsed)
				and _game.shift.delivered == 1, "Suspending pauses in place with delivered freight")
			_game.hud.pause_pressed.emit()
			_expect(not paused and _game.shift.delivered == 1, "Resume retains the current delivery")
			await _reopen(path)
			_expect(_game.phase == Dispatch.Phase.READY and _game.career.offers() == offers
				and _game.career.accepted() == id and _game.career.cash() == cash
				and _game.shift.delivered == 0 and _game.hud._action.text == "Restart shift",
				"Reopen before settlement retains the offer and restarts the same contract")
			_game.select_contract(offers[0])
			_expect(_game.shift.contract.id == id, "An accepted contract cannot be swapped")
			_game.hud._action.pressed.emit()
			await _steps(8)
		if not loss_week and day == 4:
			await _shelf_pickup()
		if loss_week and day == 1:
			await _write_off()
			total = 0
			pay = -data.loss
			_game.hud.pause_pressed.emit()
			_game.hud.clock_out_pressed.emit()
		else:
			for index: int in total:
				Delivery.reset_body(_game.shift.loads[index], data.drops[index] + Vector3.UP * 0.002, false)
				await _steps(30)
			if loss_week and day == 3:
				_expect("Watch the stock today" in _game.hud._career_note.text,
					"A returning customer remembers the loss")
		cash += pay
		var earned_today := false
		if data.customer == Contracts.CEDAR_ROUTE.customer and total == data.pickups.size() and cedar_shifts < Career.CEDAR_CLEAN_SHIFTS:
			cedar_shifts += 1
			earned_today = cedar_shifts == Career.CEDAR_CLEAN_SHIFTS
		_expect(_game.career.cedar_progress() == cedar_shifts and
			_game.career.pending_invoice().get("standing_earned", false) == earned_today,
			"Only completed Cedar shifts count and the invitation is awarded once")
		_expect(_game.phase == Dispatch.Phase.FINISHED and _game.career.day() == day + 1
			and _game.career.cash() == cash, "Day %d settles once for %d, cash %d (got %s)" %
			[day, pay, cash, _game.shift.invoice])
		_expect(_game.shift.invoice.get("delivered") == total
			and _game.shift.invoice.get("net") == pay
			and _game.hud._objective.text.begins_with("Day %d invoice" % day), "Invoice shows the settled day")
		var duplicate := _game.career.settle(id, day, _game.shift.invoice)
		_expect(duplicate != OK and _game.career.cash() == cash, "Duplicate settlement cannot pay twice")
		if day == 2 or earned_today:
			await _reopen(path)
			_expect(_game.phase == Dispatch.Phase.FINISHED and _game.shift.invoice.get("net") == pay
				and _game.career.cash() == cash, "Reopen after settlement shows the original invoice without paying again")
			if earned_today:
				_expect("Standing contract earned" in _game.hud._clock.text, "Reopening retains the Cedar invitation")
		_game.hud._dispatch_exit.pressed.emit()
		await _steps(4)
		_expect(_game.phase == Dispatch.Phase.READY and _game.career.pending_invoice().is_empty(),
			"Next day dismisses the invoice and opens Dispatch")
	var next_offers := Contracts.offers_for(6)
	next_offers.append(regular)
	_expect(_game.career.offers() == next_offers, "The opening rota and Cedar's standing offer stay available")


func _standing_route(path: String) -> void:
	var save := ConfigFile.new()
	save.load(path)
	var state: Dictionary = save.get_value("career", "state")
	var route := Contracts.CEDAR_ROUTE
	state.offers.erase(route.id)
	save.set_value("career", "state", state)
	save.save(path)
	await _reopen(path)
	_expect(_game.hud._standing_offer.visible and _game.career.cash() == state.cash and _game.career.day() == state.day,
		"An older save earns the offer from its existing receipts")
	_game.hud._standing_offer.pressed.emit()
	await _steps(4)
	var dispatch: Rect2 = _game.hud._dispatch_panel.get_global_rect()
	_expect(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(dispatch)
		and _game.shift.contract.id == route.id and not _game.hud._action.disabled,
		"The fifth offer fits Dispatch and works with the Mini Electric")
	_game.hud._action.pressed.emit()
	await _steps(10)
	var load := _game.shift.loads[1]
	await _drive(0.27, func() -> bool: return _game.truck.position.z - load.position.z < 1.30, 1000)
	await _brake()
	await _lift(1.0, 30)
	_expect(load.tine_truck == _game.truck and load.position.y > 0.07, "The Mini can pick up Cedar's route stock")
	await _drive(-0.47, func() -> bool: return load.position.z > route.drops[1].z - 0.17, 1000)
	await _brake()
	await _lift(-1.0, 45)
	await _drive(-0.26, func() -> bool: return _game.mast.pallet_is_clear(load), 350)
	await _brake()
	await _steps(28)
	_expect(_game.shift.delivered == 1, "A physically driven Cedar pallet counts after withdrawal")
	for index: int in [0, 2]:
		Delivery.reset_body(_game.shift.loads[index], route.drops[index] + Vector3.UP * 0.002, false)
		await _steps(30)
	_expect(_game.phase == Dispatch.Phase.FINISHED and _game.shift.invoice.get("labour") == 330
		and not _game.shift.invoice.has("standing_earned"), "The standing route pays through the ordinary invoice")
	_game.hud._dispatch_exit.pressed.emit()
	await _steps(4)
	_expect(_game.hud._standing_offer.visible, "The route can be booked again on the following day")


func _yard_delivery() -> void:
	var yard := _game.yard
	var load := _game.shift.loads[0]
	_expect(yard.has_node("FreightYardKit") and _game.rival == null and _game.feedback._yard_ambience,
		"Paid yard has its own scenery and outdoor mix")
	_expect(not yard.crossing.contract_warning_at(_game.truck.position, Vector3.BACK),
		"Traffic warning clears while driving away")
	await _yard_drive(-1, func() -> bool: return _game.truck.position.z - load.position.z < 1.30)
	await _brake()
	await _lift(1.0, 36)
	_expect(load.tine_truck == _game.truck and load.position.y > 0.07, "Mini Electric lifts yard freight (truck %s, load %s)" % [_game.truck.position, load.position])
	await _yard_drive(1, func() -> bool: return load.position.z > Contracts.YARD.drops[0].z - 0.17)
	await _brake()
	await _lift(-1.0, 50)
	await _drive(-0.50, func() -> bool: return _game.mast.pallet_is_clear(load), 200)
	await _brake()
	await _steps(32)
	_expect(_game.shift.delivered == 1 and _game.phase == Dispatch.Phase.RUNNING,
		"One physically driven yard delivery pays independently of traffic")


func _yard_drive(direction: float, reached: Callable) -> void:
	for step: int in 2000:
		if reached.call():
			return
		var at := _game.truck.position
		var gap := (Dispatch.Yard.Crossing.CROSS_Z - at.z) * direction
		var wait := gap > 2.4 and gap < 3.8 and _game.yard.crossing.contract_blocks(at.x)
		_game.controls.brake = wait
		var first := _game.shift.loads[0]
		var approach := _game.truck.position.z - first.position.z < 3.3
		_game.controls.drive = 0.0 if wait else (0.28 if direction < 0.0 and approach else 0.55) * -direction
		await physics_frame
	_expect(false, "Timed out traversing the yard at %s" % str(_game.truck.position))


func _shelf_pickup() -> void:
	var load := _game.shift.loads[0]
	_expect(absf(load.position.y - 0.90) < 0.03, "Shelf stand holds freight at pick height")
	await _lift(1.0, 73)
	await _drive(0.30, func() -> bool: return _game.truck.position.z - load.position.z < 1.31, 700)
	await _brake()
	await _lift(1.0, 32)
	await _drive(-0.42, func() -> bool: return _game.truck.position.z > 3.7, 500)
	await _brake()
	_expect(load.tine_truck == _game.truck and load.position.y > 1.03 and not load.cargo_damaged,
		"The starter truck can lift shelf stock and back away (truck %s, load %s)" % [_game.truck.position, load.position])
	_game.mast.reset()


func _write_off() -> void:
	var load := _game.shift.loads[0]
	Delivery.reset_body(load, load.position + Vector3.UP * 2.2, false)
	await _steps(75)
	_expect(load.cargo_damaged, "A hard fall physically crushes stock")
	Delivery.reset_body(load, load.position + Vector3.UP * 2.2, false)
	await _steps(75)


func _drive(pedal: float, reached: Callable, limit: int) -> void:
	_game.controls.drive = pedal
	_game.controls.brake = false
	for step: int in limit:
		if reached.call():
			return
		await physics_frame
	_expect(false, "Drive target timed out at %s" % str(_game.truck.position))


func _brake() -> void:
	_game.controls.drive = 0.0
	_game.controls.brake = true
	await _steps(36)


func _lift(value: float, frames: int) -> void:
	_game.controls.lift = value
	await _steps(frames)
	_game.controls.lift = 0.0


func _open(path: String) -> void:
	_game = Main.instantiate()
	_game.options_path = _path + ".options"
	_game.career_path = path
	_game.from_main_menu = true
	root.add_child(_game)
	await _steps(3)


func _close() -> void:
	root.remove_child(_game)
	_game.queue_free()
	await process_frame


func _reopen(path: String) -> void:
	await _close()
	await _open(path)


func _steps(count: int) -> void:
	for step: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
