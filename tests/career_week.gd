extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Dispatch := preload("res://scripts/dispatch.gd")
const Career := preload("res://scripts/career.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Truck := preload("res://scripts/truck.gd")
const Fixture := preload("res://tests/authored_shift_fixture.gd")
const Delivery := preload("res://scripts/delivery.gd")
const PaidShift := preload("res://scripts/paid_shift.gd")
const Hints := preload("res://scripts/shift_hints.gd")
const Clients := preload("res://scripts/clients.gd")

const AUTHORED_WEEK := [
	["morning_receiving", "dock_staging", "floor_returns"],
	["floor_returns", "yard_outbound", "shelf_rotation"],
	["dock_staging", "gate_collection", "shelf_top_up"],
	["floor_returns", "shelf_rotation", "yard_outbound"],
	["morning_receiving", "gate_collection", "shelf_top_up"],
]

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
	if "--pneumatic" in OS.get_cmdline_user_args():
		await _pneumatic_book()
		DirAccess.remove_absolute(_path)
		DirAccess.remove_absolute(_path + ".options")
		if _failures == 0:
			print("Pneumatic career passed: Dealer, equipment gates, booked shift restore, apron deliveries and invoices.")
		quit(mini(_failures, 1))
		return
	if "--reach" in OS.get_cmdline_user_args():
		await _reach_book()
		DirAccess.remove_absolute(_path)
		DirAccess.remove_absolute(_path + ".options")
		if _failures == 0:
			print("Reach career passed: Day 9 offers, equipment gating, Dealer purchase and booked shift restore.")
		quit(mini(_failures, 1))
		return
	_cedar_conversion(_path + ".old")
	await _orientation_and_hints(_path + ".hints")
	await _open(_path)
	var pick := ["morning_receiving", "yard_outbound", "shelf_top_up", "shelf_rotation", "gate_collection"]
	await _week(_path, pick, false)
	await _standing_route(_path)
	await _close()
	await _expanded_book(_path + ".expanded")
	await _open(_path + ".loss")
	await _week(_path + ".loss", ["dock_staging", "floor_returns", "gate_collection", "shelf_rotation", "shelf_top_up"], true)
	await _close()
	for path: String in [_path, _path + ".loss", _path + ".expanded", _path + ".options"]:
		DirAccess.remove_absolute(path)
	if _failures == 0:
		print("Career week passed: saved invoices, Cedar's standing route, the LPG fleet and expanded freight.")
	quit(mini(_failures, 1))


## A save from before client standing converts Cedar's clean shifts, keeps its booking and
## still gets the standing route after three clean Cedar shifts.
func _cedar_conversion(path: String) -> void:
	var cedar := Contracts.CEDAR_ROUTE.customer as String
	for case: Array in [[3, 5], [2, 4]]:
		var career := Career.new(path)
		var booked: String = career.offers()[0]
		_expect(career.accept(booked, true) == OK, "Book a shift in the old save")
		var quote := career.quote(booked)
		var save := ConfigFile.new()
		save.load(path)
		var state: Dictionary = save.get_value("career", "state")
		for field: String in ["save_version", "clients", "messages"]:
			state.erase(field)
		var receipts := []
		var clean: int = case[0]
		for index: int in clean + 1:
			var write_off := index == 1
			var id: String = "dock_staging" if write_off else "floor_returns"
			receipts.append({"day": index + 1, "contract": id, "customer": Contracts.BOOK[id].customer,
				"reason": "Delivered", "delivered": 3, "total": 3, "labour": 240, "bonus": 0,
				"charges": 90 if write_off else 0, "net": 150 if write_off else 240, "losses": []})
		if clean == 2:
			# A Cedar write-off between the clean shifts.
			receipts[1].contract = "shelf_rotation"
			receipts[1].customer = cedar
		state.receipts = receipts
		state.day = receipts.size() + 1
		save.set_value("career", "state", state)
		_expect(save.save(path) == OK, "Write a save from before client standing")
		career = Career.new(path)
		save.load(path)
		var converted: Dictionary = save.get_value("career", "state")
		_expect(career.error == OK and career.standing(cedar) == case[1] and converted.get("save_version") == Career.SAVE_VERSION
			and converted.clients.has(cedar) and converted.messages == [],
			"%d clean Cedar shifts convert to standing %d, got %d" % [clean, case[1], career.standing(cedar)])
		_expect(career.accepted() == booked and career.quote(booked) == quote, "The booked shift keeps its terms")
		if clean == 3:
			_expect(career.standing(Contracts.DOCK.customer) == 1, "Other clients replay their receipts")
		career._state.accepted = ""
		career._state.erase("booking")
		career._state.offers = []
		career._state.board = {}
		_expect(career.pass_day() == OK, "Open the next board")
		_expect(career.offers().any(func(id: String) -> bool: return career.contract_for(id).get("standing", false))
			== (clean == 3), "Only a converted standing 5 brings Cedar's route")
		DirAccess.remove_absolute(path)


## Existing saves never see Orientation. A first-time hint shows once per slot and never with hints off.
func _orientation_and_hints(path: String) -> void:
	var named := Career.new(path, "Old Yard", {})
	_expect(named.orientation_pending(), "A career made from the menu has Orientation pending")
	var save := ConfigFile.new()
	save.load(path)
	var state: Dictionary = save.get_value("career", "state")
	state.erase("orientation")
	save.set_value("career", "state", state)
	save.save(path)
	for legacy: String in [path, path + ".plain"]:
		await _open(legacy)
		_expect(_game.career.error == OK and _game.career.day() == 1 and not _game.career.orientation_pending()
			and not _game.hud._orientation_card.visible and _game.hud._job_board.visible
			and not _game.hud._job_board.disabled, "An existing Day 1 save opens without Orientation: " + legacy)
		_game._start_orientation()
		await _steps(4)
		_expect(_game._orientation == null and _game.phase == Dispatch.Phase.READY, "Orientation cannot start on an old save")
		await _close()
	DirAccess.remove_absolute(path + ".plain")

	var receipt := {"day": 1, "delivered": 3, "total": 3, "labour": 405, "bonus": 0, "charges": 0, "net": 405,
		"contract": Contracts.SHELF.id, "customer": Contracts.SHELF.customer, "reason": "Order complete", "losses": []}
	state.receipts = [receipt]
	save.set_value("career", "state", state)
	save.save(path)
	var veteran := Career.new(path)
	_expect(veteran.hint_seen("raised") and not veteran.hint_seen("fragile"),
		"A mechanic already done in an older shift skips its hint")
	state.receipts = []
	_expect(Fixture.write(path, state, ["shelf_rotation", "floor_returns", "dock_staging"]) == OK, "Prepare the hint fixture")
	await _open(path)
	await _start_offer("shelf_rotation")
	var hint := {}
	for frame: int in 150:
		if _game.shift.notice().get("kind", -1) == PaidShift.Notice.INFO:
			hint = _game.shift.notice()
			break
		await physics_frame
	_expect(hint.get("text", "") == Hints.text("raised") and _game.hud._notice_panel.visible
		and _game.hud._notice_text.text == hint.get("text", ""), "The raised stand hint shows as an info notice")
	_expect(Career.new(path).hint_seen("raised"), "The hint is saved as seen")
	_game.hud.pause_pressed.emit()
	_expect(_game.hud._practise.visible and _game.hud._practise.text == "Practise: Shelf lift"
		and _game.hud._pause_hints.visible and _game.hud._pause_hints.text == "Hints on",
		"Pause names the Shelf lift lesson and the Hints switch")
	_game.hud._practise.pressed.emit()
	_expect("Practice › Shelf lift" in _game.hud._practise.text and paused, "Practise says where the lesson is and ends nothing")
	_game.hud.pause_pressed.emit()
	await _reopen(path)
	await _start_offer("shelf_rotation")
	_expect(await _no_hint(150), "The hint does not show again after reopening")
	await _close()

	var options := ConfigFile.new()
	options.load(_path + ".options")
	options.set_value("play", "hints", false)
	options.save(_path + ".options")
	_expect(Fixture.write(path + ".off", state, ["shelf_rotation", "floor_returns", "dock_staging"]) == OK,
		"Prepare a fresh slot with hints off")
	await _open(path + ".off")
	await _start_offer("shelf_rotation")
	_expect(await _no_hint(150) and not _game.career.hint_seen("raised"), "Hints off shows none and marks none")
	_game.hud.pause_pressed.emit()
	_expect(_game.hud._pause_hints.text == "Hints off", "Pause shows Hints off")
	_game.hud._pause_hints.pressed.emit()
	options.load(_path + ".options")
	_expect(options.get_value("play", "hints") == true, "The Hints switch is saved with the other options")
	options.set_value("play", "hints", true)
	options.save(_path + ".options")
	_game.hud.pause_pressed.emit()
	await _close()
	for leftover: String in [path, path + ".off"]:
		DirAccess.remove_absolute(leftover)


func _start_offer(id: String) -> void:
	var offers := _game.career.offers()
	_game.hud._contract_buttons[offers.find(id)].pressed.emit()
	await _steps(3)
	_game.hud._action.pressed.emit()
	await _steps(10)
	_expect(_game.phase == Dispatch.Phase.RUNNING and _game.shift.contract.id == id, "Start " + id)


func _no_hint(frames: int) -> bool:
	for frame: int in frames:
		if _game.shift.notice().get("kind", -1) == PaidShift.Notice.INFO:
			return false
		await physics_frame
	return true


func _week(path: String, picks: Array, loss_week: bool) -> void:
	var cash := 0
	var cedar_shifts := 0
	var regular := Contracts.CEDAR_ROUTE.id as String
	for day: int in range(1, 6):
		var id: String = picks[day - 1]
		var data: Dictionary = Contracts.BOOK[id]
		var expected_offers: Array = AUTHORED_WEEK[day - 1].duplicate()
		if cedar_shifts >= Career.CEDAR_CLEAN_SHIFTS:
			expected_offers.append(regular)
		await _fixture_offers(path, expected_offers)
		var offers := _game.career.offers()
		_expect(_game.career.day() == day and _game.career.cash() == cash
			and offers == expected_offers, "Dispatch loads day %d" % day)
		_expect((_game.career.standing(Contracts.CEDAR_ROUTE.customer) == Clients.REGULAR) == (regular in expected_offers),
			"Cedar's offer appears when earned")
		_expect(offers.any(func(offer: String) -> bool:
			return offer in ["morning_receiving", "floor_returns", "dock_staging"]), "Every day has floor work")
		var terms: String = _game.hud._money(data.loss * data.pickups.size()) + " max charge"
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
				and _game.shift.delivered == 0 and _game.hud._action.text == "Start shift"
				and _game.hud._job_warning.text == "Your booked shift starts from the beginning.",
				"Reopen before settlement retains the offer and restarts the same contract")
			_game.hud._job_board.pressed.emit()
			var alternate: String = offers[0] if offers[0] != id else offers[1]
			_game.hud._contract_buttons[offers.find(alternate)].pressed.emit()
			await _steps(3)
			_expect(_game.shift.contract.id == alternate and _game.career.accepted() == id,
				"Browsing another job keeps the saved booking")
			_game.hud._contract_buttons[offers.find(id)].pressed.emit()
			await _steps(3)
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
				_expect("Watch the stock today" in _game.hud._job_brief.text,
					"A returning customer remembers the loss")
		cash += pay
		var earned_today := false
		if data.customer == Contracts.CEDAR_ROUTE.customer and total == data.pickups.size() and cedar_shifts < Career.CEDAR_CLEAN_SHIFTS:
			cedar_shifts += 1
			earned_today = cedar_shifts == Career.CEDAR_CLEAN_SHIFTS
		_expect(_game.career.standing(Contracts.CEDAR_ROUTE.customer) == Clients.DEFAULT + cedar_shifts and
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
	var next_offers := _game.career.offers()
	_expect(next_offers.any(func(id: String) -> bool: return _game.career.contract_for(id).get("standing", false)),
		"The generated board includes an earned Cedar offer")


func _standing_route(path: String) -> void:
	var route := Contracts.CEDAR_ROUTE
	var offers := [Contracts.RECEIVING.id, route.id, Contracts.DOCK.id, Contracts.SHELF.id, Contracts.MACHINE_SHOP.id]
	await _fixture_offers(path, offers)
	_game.hud._job_board.pressed.emit()
	_game.hud._contract_buttons.back().pressed.emit()
	await _steps(4)
	var viewport := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	_expect(_game.hud._job_warning.is_visible_in_tree() and _game.hud._action.disabled
		and viewport.encloses(_game.hud._action.get_global_rect()),
		"A locked job on a full board keeps its equipment warning and the action in view")
	_game.hud._contract_buttons[1].pressed.emit()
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
	_expect(_game.career.offers().any(func(id: String) -> bool:
		return _game.career.contract_for(id).get("standing", false)),
		"A different regular Cedar shift can be booked on the following day")


func _yard_delivery() -> void:
	var yard := _game.yard
	var load := _game.shift.loads[0]
	_expect(yard.has_node("FreightYardKit") and _game.rival == null and _game.feedback._yard_ambience,
		"Paid yard has its own scenery and outdoor mix")
	_expect(not yard.crossing.contract_warning_at(_game.truck.position, Vector3.BACK),
		"Traffic warning clears while driving away")
	await _yard_drive(-1, func() -> bool: return _game.truck.position.z - load.position.z < 1.30)
	await _brake()
	await _lift(1.0, 23)
	_game.controls.tilt = 1.0
	await _steps(18)
	_game.controls.tilt = 0.0
	_expect(load.tine_truck == _game.truck and load.position.y > 0.07, "Mini Electric lifts yard freight (truck %s, load %s)" % [_game.truck.position, load.position])
	await _yard_drive(1, func() -> bool: return load.position.z > Contracts.YARD.drops[0].z - 0.17)
	await _brake()
	_game.controls.tilt = -1.0
	await _steps(18)
	_game.controls.tilt = 0.0
	await _lift(-1.0, 50)
	await _drive(-0.50, func() -> bool: return _game.mast.pallet_is_clear(load), 200)
	await _brake()
	await _steps(32)
	_expect(_game.shift.delivered == 1 and _game.phase == Dispatch.Phase.RUNNING,
		"One physically driven yard delivery pays independently of traffic")


func _expanded_book(path: String) -> void:
	var save := ConfigFile.new()
	var old_offers := ["morning_receiving", "dock_staging", "floor_returns", Contracts.MACHINE_SHOP.id]
	var state := {"day": 6, "cash": 6500, "offers": old_offers, "accepted": "dock_staging",
		"receipts": [], "invoice_pending": false}
	save.set_value("career", "state", state)
	save.save(path)
	var resumed := Career.new(path)
	_expect(resumed.accepted() == "dock_staging" and resumed.offers() == old_offers
		and resumed.buy_counterbalance() == ERR_INVALID_PARAMETER, "Update preserves an accepted old contract")
	state.accepted = ""
	save.set_value("career", "state", state)
	save.save(path)

	await _open(path)
	var job := Contracts.HEAVY_OUTBOUND
	var career := _game.career
	var generated := _find_family(career, job.id)
	_expect(not generated.is_empty() and career.cash() == 26000
		and career.accept(generated.get("id", "")) == ERR_UNAVAILABLE,
		"An older open board gains heavy work gated by capacity")
	await _fixture_offers(path, [Contracts.RECEIVING.id, job.id])
	career = _game.career
	_game.hud._dealer.pressed.emit()
	_game.hud._buy_counterbalance.pressed.emit()
	await _steps(4)
	_expect(career.truck() == Truck.COUNTERBALANCE and career.owns(Truck.STARTER)
		and career.cash() == 26000 - Career.COUNTERBALANCE_PRICE
		and career.buy_counterbalance() == ERR_INVALID_PARAMETER, "Dealer sells and equips the LPG truck once")
	_expect(career.buy_compact(false) == OK and career.owns(Truck.COUNTERBALANCE)
		and career.select_truck(Truck.COUNTERBALANCE) == OK, "Buying the Compact keeps the LPG truck")
	await _reopen(path)
	career = _game.career
	_expect(career.truck() == Truck.COUNTERBALANCE and career.owns(Truck.COMPACT)
		and career.owns(Truck.STARTER), "All three fleet entries survive reopening")
	_game.hud._job_board.pressed.emit()
	_game.hud._contract_buttons[career.offers().find(job.id)].pressed.emit()
	await _steps(4)
	_game.hud._action.pressed.emit()
	await _steps(12)
	var load := _game.shift.loads[0]
	_expect(load.steel_stillage and is_equal_approx(load.mass, 900.0)
		and not load.narrow_slots, "The heavy freight uses full-width steel stillages")
	await _yard_drive(-1, func() -> bool: return _game.truck.position.z - load.position.z < 1.54)
	await _brake()
	await _lift(1.0, 36)
	_expect(load.tine_truck == _game.truck and load.position.y > 0.10, "The LPG truck lifts 900 kg")
	await _yard_drive(1, func() -> bool: return load.position.z > job.drops[0].z - 0.17)
	await _brake()
	await _lift(-1.0, 50)
	await _drive(-0.26, func() -> bool: return _game.mast.pallet_is_clear(load), 350)
	await _brake()
	await _steps(32)
	_expect(_game.shift.delivered == 1 and not load.cargo_damaged,
		"A driven heavy stillage settles cleanly after fork withdrawal")
	for index: int in [1, 2]:
		Delivery.reset_body(_game.shift.loads[index], job.drops[index] + Vector3.UP * 0.002, false)
	await _steps(38)
	_expect(career.pending_invoice().get("labour") == 705 and career.pending_invoice().get("bonus") == 75,
		"The completed heavy shift earns its labour and clean bonus")
	_game.hud._dispatch_exit.pressed.emit()
	await _steps(4)

	var glass := Contracts.GLASS_STOCK
	await _fixture_offers(path, [glass.id])
	career = _game.career
	_game.hud._job_board.pressed.emit()
	_game.hud._contract_buttons[0].pressed.emit()
	await _steps(4)
	_game.hud._action.pressed.emit()
	await _steps(12)
	load = _game.shift.loads[0]
	Delivery.reset_body(load, load.position + Vector3.UP * 0.28, false)
	await _steps(40)
	_expect(load.cargo_damaged, "A short hard drop damages fragile glass")
	Delivery.reset_body(_game.shift.loads[1], glass.drops[1] + Vector3.UP * 0.002, false)
	await _steps(38)
	_expect(career.pending_invoice().get("charges") == 200
		and career.pending_invoice().get("bonus") == 0 and career.pending_invoice().get("net") == -15,
		"Broken glass incurs a write-off and costs the clean bonus")
	_game.hud._dispatch_exit.pressed.emit()
	await _steps(4)

	var raised := Contracts.TRANSFER_STANDS
	await _fixture_offers(path, [raised.id])
	_game.hud._job_board.pressed.emit()
	_game.hud._contract_buttons[0].pressed.emit()
	await _steps(4)
	_game.hud._action.pressed.emit()
	await _steps(20)
	load = _game.shift.loads[0]
	_expect(absf(load.position.y - raised.pickups[0].y) < 0.025 and not load.cargo_damaged,
		"The raised job has physical stands for the 1025 kg stillages")
	await _yard_drive(-1, func() -> bool: return _game.truck.position.z - load.position.z < 2.65)
	await _brake()
	await _lift(1.0, 57)
	await _drive(0.24, func() -> bool: return _game.truck.position.z - load.position.z < 1.54, 500)
	await _brake()
	await _lift(1.0, 32)
	_expect(load.tine_truck == _game.truck and load.position.y > 0.73,
		"The LPG truck lifts the raised stillage clear of its stand (truck %s, load %s)" %
		[_game.truck.position, load.position])
	_game.controls.tilt = 1.0
	await _steps(18)
	_game.controls.tilt = 0.0
	await _drive(-0.21, func() -> bool: return load.position.z > raised.pickups[0].z + 1.05, 600)
	await _brake()
	_expect(load.tine_truck == _game.truck and load.position.y > 0.72,
		"The raised stillage stays on the forks while backing clear (%s)" % [load.position])
	await _lift(-1.0, 64)
	_expect(load.tine_truck == _game.truck and load.position.y > 0.06 and load.position.y < 0.35,
		"The raised stillage can be lowered for travel (%s)" % [load.position])
	await _close()


func _reach_book() -> void:
	var job := Contracts.HIGH_BAY
	var save := ConfigFile.new()
	var old_day := Contracts.REACH_DAY - 1
	var state := {"day": old_day, "cash": 10500, "offers": [Contracts.RECEIVING.id, Contracts.RETURNS.id],
		"accepted": "", "receipts": [], "invoice_pending": false}
	save.set_value("career", "state", state)
	_expect(save.save(_path) == OK and Career.new(_path).buy_reach() == ERR_INVALID_PARAMETER,
		"The Reach truck is unavailable before Day 9")
	state.day = Contracts.REACH_DAY
	save.set_value("career", "state", state)
	_expect(save.save(_path) == OK, "Save a Day 9 board written before high-bay offers")
	await _open(_path)
	var career := _game.career
	job = _find_family(career, job.id)
	var offer := career.offers().find(job.get("id", ""))
	if offer < 0:
		_expect(false, "An older Day 9 save gains a generated high-bay offer")
		await _close()
		return
	_expect(offer >= 0 and career.offers().size() == 5 and career.accept(job.id) == ERR_UNAVAILABLE,
		"An older Day 9 save gains high-bay work that can be rented")
	_game.select_contract(job.id)
	await _steps(4)
	_expect(not _game.hud._action.disabled and "Rent & start" in _game.hud._action.text
		and _game.warehouse.has_node("HighBay"), "Dispatch previews the high bay and explains the requirement")
	_game.select_contract(career.offers()[0])
	await _steps(4)
	_expect(not _game.warehouse.has_node("HighBay"), "The high-bay layout clears when choosing other work")
	_game.hud._dealer.pressed.emit()
	_expect(_game.hud._buy_reach.is_visible_in_tree() and not _game.hud._buy_reach.disabled,
		"Dealer shows the affordable Reach truck")
	_game.hud._buy_reach.pressed.emit()
	await _steps(4)
	_expect(career.truck() == Truck.REACH and _game.truck.profile_index == Truck.REACH
		and career.cash() == 42000 - Career.REACH_PRICE and career.buy_reach() == ERR_INVALID_PARAMETER,
		"Buying Reach equips it and charges the purchase once")
	_expect(career.buy_compact(false) == OK and career.buy_counterbalance() == OK
		and career.select_truck(Truck.REACH) == OK, "A career may keep all four truck models")
	await _reopen(_path)
	career = _game.career
	_expect(career.error == OK and career.truck() == Truck.REACH
		and career.owns(Truck.STARTER) and career.owns(Truck.COMPACT) and career.owns(Truck.COUNTERBALANCE),
		"A four-truck fleet with Reach equipped survives opening the save")
	_expect(not Contracts.equipment_requirement(Contracts.YARD, Truck.REACH).is_empty(),
		"The Reach truck is restricted to indoor work")
	_game.hud._job_board.pressed.emit()
	_game.hud._contract_buttons[offer].pressed.emit()
	await _steps(4)
	_game.hud._action.pressed.emit()
	await _steps(12)
	_expect(_game.phase == Dispatch.Phase.RUNNING and career.accepted() == job.id
		and _game.shift.loads.size() == job.pickups.size(), "The equipped Reach can book and start the job")
	await _reopen(_path)
	_expect(_game.career.accepted() == job.id and _game.truck.profile_index == Truck.REACH
		and _game.warehouse.has_node("HighBay") and not _game.career.can_change_truck(),
		"Reopening a booked shift restores the Reach truck and its high-bay layout")
	await _close()


func _pneumatic_book() -> void:
	var indoor := Contracts.HEAVY_INDOOR
	var yard_job := Contracts.ROUGH_TRANSFER
	var cash := 6200
	var save := ConfigFile.new()
	var state := {"day": Contracts.PNEUMATIC_DAY - 1, "cash": cash,
		"offers": [Contracts.RECEIVING.id, Contracts.HEAVY_INDOOR.id], "accepted": "",
		"receipts": [], "invoice_pending": false, "fleet": [Truck.STARTER, Truck.COUNTERBALANCE],
		"truck": Truck.COUNTERBALANCE}
	save.set_value("career", "state", state)
	_expect(save.save(_path) == OK and Career.new(_path).buy_pneumatic() == ERR_INVALID_PARAMETER,
		"The diesel is unavailable before Day 10")
	_expect(Contracts.equipment_requirement(indoor, Truck.COUNTERBALANCE).is_empty()
		and not Contracts.equipment_requirement(indoor, Truck.PNEUMATIC).is_empty()
		and not Contracts.equipment_requirement(yard_job, Truck.COUNTERBALANCE).is_empty(),
		"The LPG truck and diesel have distinct jobs")

	state.day = Contracts.PNEUMATIC_DAY
	state.offers = [Contracts.RECEIVING.id, Contracts.HEAVY_OUTBOUND.id, Contracts.TOP_UP.id, Contracts.MACHINE_SHOP.id]
	state.accepted = Contracts.HEAVY_OUTBOUND.id
	save.set_value("career", "state", state)
	_expect(save.save(_path) == OK and Career.new(_path).accepted() == Contracts.HEAVY_OUTBOUND.id,
		"An older Day 10 LPG yard booking still opens")
	state.accepted = ""
	save.set_value("career", "state", state)
	_expect(save.save(_path) == OK, "Save the older open Day 10 board")
	await _open(_path)
	var career := _game.career
	yard_job = _find_family(career, yard_job.id)
	if yard_job.is_empty():
		_expect(false, "The Day 10 board gets a generated diesel shift")
		await _close()
		return
	_expect(career.accept(yard_job.id) == ERR_UNAVAILABLE,
		"The Day 10 diesel job is locked for the LPG truck")
	_game.select_contract(yard_job.id)
	await _steps(3)
	_expect(not _game.hud._action.disabled and "Rent & start" in _game.hud._action.text
		and _game.yard != null and _game.yard.has_node("RaisedTransferApron"),
		"Dispatch previews the raised apron and its equipment requirement")
	_game.select_contract(career.offers()[0])
	await _steps(3)
	var apron := _game.yard.get_node("RaisedTransferApron") as Node3D
	var deck := apron.get_node("TransferDeck") as StaticBody3D
	_expect(not apron.visible and deck.collision_layer == 0, "The apron is cleared when leaving the yard job")
	_game.hud._dealer.pressed.emit()
	await _steps(2)
	var viewport := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	_expect(_game.hud._buy_pneumatic.is_visible_in_tree() and not _game.hud._buy_pneumatic.disabled
		and viewport.encloses(_game.hud._dealer.get_global_rect()), "The Diesel offer and Dealer navigation fit the screen")
	_game.hud._buy_pneumatic.pressed.emit()
	await _steps(3)
	_expect(career.truck() == Truck.PNEUMATIC and _game.truck.profile_index == Truck.PNEUMATIC
		and career.owns(Truck.COUNTERBALANCE) and career.cash() == cash * 4 - Career.PNEUMATIC_PRICE
		and career.buy_pneumatic() == ERR_INVALID_PARAMETER, "Buying the diesel equips it and debits the price once")
	_game.select_contract(yard_job.id)
	await _steps(3)
	_game.start_or_restart()
	await _steps(10)
	_expect(career.accepted() == yard_job.id and _game.phase == Dispatch.Phase.RUNNING
		and _game.shift.loads[0].steel_stillage and is_equal_approx(_game.shift.loads[0].mass, yard_job.mass),
		"The new truck can book and start the 1350 kg stillage job")
	await _reopen(_path)
	_expect(_game.career.accepted() == yard_job.id and _game.truck.profile_index == Truck.PNEUMATIC
		and _game.yard.has_node("RaisedTransferApron"), "Reopening restores the truck and its booked yard layout")
	_game.start_or_restart()
	await _steps(10)
	for i: int in yard_job.drops.size():
		Delivery.reset_body(_game.shift.loads[i], yard_job.drops[i] + Vector3.UP * 0.01, false)
	await _steps(45)
	var invoice := _game.career.pending_invoice()
	_expect(invoice.get("delivered") == yard_job.drops.size() and invoice.get("charges") == 0
		and invoice.get("net") == _game.shift.quote.net + yard_job.bonus_cap,
		"All three stillages settle at apron height and earn the full invoice")
	_game.hud._dispatch_exit.pressed.emit()
	await _steps(4)
	await _fixture_offers(_path, [Contracts.RECEIVING.id, indoor.id])

	_game.hud._dealer.pressed.emit()
	_game.hud._fleet_buttons[Truck.COUNTERBALANCE].pressed.emit()
	await _steps(3)
	_game.select_contract(indoor.id)
	await _steps(3)
	_game.start_or_restart()
	await _steps(24)
	_expect(_game.career.accepted() == indoor.id and _game.truck.profile_index == Truck.COUNTERBALANCE
		and absf(_game.shift.loads[1].position.y - indoor.pickups[1].y) < 0.035,
		"The LPG contract starts and its raised stillage rests on the pickup stand")
	for i: int in indoor.drops.size():
		Delivery.reset_body(_game.shift.loads[i], indoor.drops[i] + Vector3.UP * 0.01, false)
	await _steps(45)
	_expect(_game.career.pending_invoice().get("delivered") == indoor.drops.size(),
		"Heavy Restock accepts floor and raised deliveries")
	await _close()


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


func _find_family(career: Career, family: String) -> Dictionary:
	for id: String in career.offers():
		var offer := career.contract_for(id)
		if offer.get("family", offer.id) == family:
			return offer
	return {}


func _fixture_offers(path: String, offers: Array) -> void:
	var saved := ConfigFile.new()
	saved.load(path)
	_expect(Fixture.write(path, saved.get_value("career", "state"), offers) == OK, "Prepare the authored route fixture")
	await _reopen(path)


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
