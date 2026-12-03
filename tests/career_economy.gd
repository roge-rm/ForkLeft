extends SceneTree

const Career := preload("res://scripts/career.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Economy := preload("res://scripts/career_economy.gd")
const JobBoard := preload("res://scripts/job_board.gd")
const Truck := preload("res://scripts/truck.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Main := preload("res://scenes/main.tscn")

var _failures := 0
var _path := "user://economy-%d" % Time.get_ticks_usec()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for seed_value: int in [62, 193, 561]:
		for strategy: String in ["cautious", "highest_net", "keep_mini", "damage"]:
			_simulate(seed_value, strategy)
	_check_grades()
	_check_migration()
	_check_upgrades()
	await _check_rental()
	if _failures == 0:
		print("Career economy passed: purchase timing, damage recovery, safe migration and rental restart.")
	quit(mini(_failures, 1))


func _simulate(seed_value: int, strategy: String) -> void:
	var path := _path + ".simulation"
	_write_day(path, 1, seed_value, 0)
	var career := Career.new(path)
	var compact_day := 0
	var specialist_day := 0
	var sites := {}
	for day: int in range(1, 27):
		var selected := ""
		var best := -1.0
		for id: String in career.offers():
			var quote := career.quote(id)
			if quote.is_empty() or (strategy != "highest_net" and quote.rental > 0):
				continue
			var offer := career.contract_for(id)
			var score := float(quote.net) + (float(offer.bonus_cap) if strategy == "highest_net" else 0.0)
			if strategy in ["cautious", "damage", "keep_mini"]:
				if offer.callout > 160 and (compact_day == 0 or not offer.get("standing", false)):
					continue
				score = 20.0 * quote.net / offer.deadline
				if offer.get("yard", false) == (day % 2 == 0):
					score += 12.0
			if score > best:
				best = score
				selected = id
		_expect(not selected.is_empty(), "%s can get work on day %d" % [strategy, day])
		if selected.is_empty():
			break
		var quote := career.quote(selected)
		var offer := career.contract_for(selected)
		sites[JobBoard.site_of(offer)] = true
		if offer.callout == 160 and quote.truck == Truck.STARTER:
			var bundle_allowance := 110 if offer.get("cargo_kind") == "bundle" else 0
			# Priority work pays more than the opening band.
			var top := Economy.PRIORITY_PAY if offer.get("priority", false) else 1.0
			_expect(quote.gross >= 600 and quote.gross <= (950 + bundle_allowance) * top + 10 \
				and quote.net >= 550 and quote.net <= (850 + bundle_allowance) * top + 10,
				"Starter quote in opening band (gross %d net %d)" % [quote.gross, quote.net])
		var cash := career.cash()
		_expect(career.accept(selected, true) == OK and career.cash() == cash - quote.rental, "Book and charge once")
		var count: int = offer.pickups.size()
		var spoiled := count if strategy == "damage" and day in [1, 2, 5] else 0
		var bonus: int = offer.bonus_cap if strategy == "highest_net" else 0
		var invoice := _invoice(count, spoiled, bonus)
		invoice.charges = spoiled * offer.loss
		var expected := Economy.settlement(offer, quote, count - spoiled, bonus, 0, invoice.charges)
		_expect(career.settle(selected, day, invoice) == OK and career.cash() == cash + expected.net,
			"Net includes all costs and loss of labour")
		if spoiled == count:
			_expect(expected.net >= -500 and career.pending_invoice().labour == 0, "A bad opening shift has bounded losses")
		_expect(career.acknowledge_invoice() == OK, "Finish invoicing")
		if compact_day == 0 and career.buy_compact(strategy != "keep_mini") == OK:
			compact_day = day
		if compact_day > 0 and specialist_day == 0 and career.buy_reach() == OK:
			specialist_day = day
			career.select_truck(Truck.COMPACT)
	_expect(sites.size() >= 2, "Career has more than one viable earning route")
	match strategy:
		"cautious":
			_expect(compact_day in range(5, 9) and specialist_day in range(12, 26), "Reach purchase with no rentals or heavy work")
		"highest_net":
			_expect(compact_day in range(4, 9) and specialist_day in range(12, 21), "Highest-net purchase window")
		"keep_mini":
			_expect(compact_day in range(12, 19) and career.owns(Truck.STARTER), "Retaining the Mini purchase window")
		"damage":
			_expect(compact_day in range(8, 14) and career.cash() > 0, "Recover after three written-off shifts")
	print("%s seed %d: Compact after %d shifts, Reach after %d" % [strategy, seed_value, compact_day, specialist_day])
	DirAccess.remove_absolute(path)


func _check_grades() -> void:
	var fleet := [Truck.STARTER, Truck.COMPACT, Truck.COUNTERBALANCE, Truck.REACH, Truck.PNEUMATIC,
		Truck.ROUGH_NIMBLE, Truck.ROUGH_HEAVY, Truck.STAND_UP, Truck.INDUSTRIAL, Truck.HANDLER]
	var seen := {}
	var recent := []
	var checked := 0
	var late := 0
	for day: int in range(1, 121):
		for offer: Dictionary in JobBoard.generate(day, 7731, fleet if day > 40 else [Truck.STARTER], day > 5, seen, recent).values():
			Economy.price_offer(offer)
			checked += 1
			if not Economy.graded(offer) or offer.target >= offer.deadline or offer.target <= 0.0:
				late += 1
				if late <= 3:
					push_error("%s target %.0f s against a %.0f s deadline" % [offer.family, offer.target, offer.deadline])
	_expect(checked > 500 and late == 0, "Every new offer has a target inside its deadline")

	var offer: Dictionary = JobBoard.generate(1, 62, [Truck.STARTER], false, {}, []).values()[0]
	Economy.price_offer(offer)
	var gross: int = offer.callout + offer.rate * offer.pickups.size()
	_expect(offer.grade_bonus == [0, 0, roundi(gross * 0.05), roundi(gross * 0.15)] and offer.bonus_cap == offer.grade_bonus[3],
		"Grade bonus pays nothing, nothing, 5%% and 15%% of gross (%s on %d)" % [offer.grade_bonus, gross])
	var count: int = offer.pickups.size()
	var target: float = offer.target
	_expect(Economy.grade(offer, count - 1, 0, 60.0, 0) == 0, "A missing load earns no stars")
	_expect(Economy.grade(offer, count, 1, target, 0) == 1, "A dropped load holds a fast shift at one star")
	_expect(Economy.grade(offer, count, 0, target, 1) == 1, "A hard contact holds a fast shift at one star")
	_expect(Economy.grade(offer, count, 0, offer.deadline, 0) == 2, "Clean and over the target earns two stars")
	_expect(Economy.grade(offer, count, 0, target, 0) == 3, "Clean, on target and no contacts earns three stars")
	for stars: int in 4:
		_expect(Economy.shift_bonus(offer, stars, target) == offer.grade_bonus[stars], "Grade bonus for %d stars" % stars)

	# Terms quoted before grading keep the per-minute bonus.
	var old := offer.duplicate(true)
	for field: String in ["terms", "target", "grade_bonus"]:
		old.erase(field)
	old.bonus_rate = 9
	old.bonus_cap = 36
	_expect(not Economy.graded(old) and Economy.shift_bonus(old, 2, old.deadline - 150.0) == 18
		and Economy.shift_bonus(old, 3, 10.0) == 36 and Economy.shift_bonus(old, 1, 10.0) == 36
		and Economy.shift_bonus(old, 0, 10.0) == 0,
		"Old terms pay per minute saved up to the cap")


func _check_migration() -> void:
	var path := _path + ".legacy"
	for old_cash: int in [450, 1100, 3775]:
		_write_day(path, 9, 442, old_cash, true)
		var career := Career.new(path)
		var trade_cash := Career.COMPACT_PRICE - Career.MINI_TRADE
		_expect(career.error == OK and career.cash() == 4 * old_cash and (old_cash >= 1100) == (career.cash() >= trade_cash),
			"Keep legacy ability to trade up at representative balances")
		_expect(Career.new(path).cash() == career.cash() and career.wallet_adjustment() == 3 * old_cash,
			"Wallet adjustment is persisted once")
	var save := ConfigFile.new()
	save.set_value("career", "state", {"day": 3, "cash": 1100, "accepted": Contracts.RECEIVING.id,
		"offers": [Contracts.RECEIVING.id], "receipts": [], "invoice_pending": false})
	_expect(save.save(path) == OK, "Write a legacy booking")
	var booked := Career.new(path)
	_expect(booked.cash() == 1100 and booked.contract_for(booked.accepted()) == Contracts.RECEIVING,
		"Booked legacy terms survive until settlement")
	var invoice := _invoice(5, 0, 0)
	invoice.delivered = 2
	invoice.labour = 160
	invoice.net = 160
	_expect(booked.settle(booked.accepted(), booked.day(), invoice) == OK, "Settle legacy terms")
	booked = Career.new(path)
	_expect(booked.cash() == 1260 and booked.pending_invoice().net == 160, "Pending invoice keeps old figures")
	_expect(booked.acknowledge_invoice() == OK and booked.cash() == 5040, "Migrate after the legacy invoice")
	save.load(path)
	_expect(save.get_value("career", "state").receipts[0].net == 160, "Keep the historical receipt unchanged")
	_write_day(path, 4, 846, 1100, true)
	save.load(path)
	var state: Dictionary = save.get_value("career", "state")
	var id: String = state.offers[0]
	state.accepted = id
	var original: Dictionary = state.board[id]
	save.set_value("career", "state", state)
	_expect(save.save(path) == OK, "Write a booked shift from the generated-board version")
	booked = Career.new(path)
	_expect(booked.error == OK and booked.cash() == 1100 and booked.contract_for(id) == original,
		"Preserve a booked generated layout and its old terms")
	_expect(booked.settle(id, 4, invoice) == OK, "Settle the booked generated shift")
	booked = Career.new(path)
	_expect(booked.error == OK and booked.contract_for(id) == original and booked.pending_invoice().net == 160,
		"Reopen an old generated invoice and the layout it used")
	_expect(booked.acknowledge_invoice() == OK and booked.cash() == 5040
		and booked.contract_for(booked.offers()[0]).has("callout"), "Reprice the next board after showing the old invoice")
	DirAccess.remove_absolute(path)


## Per-truck upgrades and paint: prices, cash, saving, old saves, rentals and the Mini trade-in.
func _check_upgrades() -> void:
	var path := _path + ".upgrades"
	_write_day(path, 9, 442, 0)
	var old := Career.new(path)
	_expect(old.error == OK and old.truck_kit(Truck.STARTER) == {"upgrades": [], "paint": 0},
		"A save from before upgrades opens with none fitted and factory paint")
	var save := ConfigFile.new()
	save.load(path)
	var state: Dictionary = save.get_value("career", "state")
	state.fleet = [Truck.STARTER, Truck.COMPACT]
	state.truck = Truck.COMPACT
	save.set_value("career", "state", state)
	save.save(path)
	_expect(Economy.upgrade_price("fork_camera", Truck.COMPACT) == 900 and Economy.upgrade_price("quiet_drive", Truck.STARTER) == 200
		and Economy.paint_price(Truck.COMPACT) == 150 and Economy.upgrade_price("fork_camera", Truck.HANDLER) == 1350
		and Economy.upgrade_price("grip_tires", Truck.PNEUMATIC) == 720 and Economy.paint_price(Truck.INDUSTRIAL) == 230,
		"Upgrade prices rise a little for bigger trucks")
	var total := 0
	for id: String in Economy.UPGRADES:
		total += Economy.upgrade_price(id, Truck.COMPACT)
	_set_cash(path, total + Economy.paint_price(Truck.COMPACT) - 1)
	var career := Career.new(path)
	for id: String in Economy.UPGRADES:
		var cash := career.cash()
		_expect(career.buy_upgrade(Truck.COMPACT, id) == OK and career.cash() == cash - Economy.upgrade_price(id, Truck.COMPACT)
			and career.has_upgrade(Truck.COMPACT, id), "Buying %s costs its price" % id)
		_expect(career.buy_upgrade(Truck.COMPACT, id) == ERR_INVALID_PARAMETER, "%s can only be bought once" % id)
	_expect(career.cash() == Economy.paint_price(Truck.COMPACT) - 1 and career.repaint(Truck.COMPACT, 1) == ERR_UNAVAILABLE
		and career.truck_kit(Truck.COMPACT).paint == 0, "Paint needs enough cash")
	_expect(career.buy_upgrade(Truck.STARTER, "fork_laser") == ERR_UNAVAILABLE and not career.has_upgrade(Truck.STARTER, "fork_laser"),
		"An upgrade needs enough cash")
	_expect(career.buy_upgrade(Truck.COUNTERBALANCE, "fork_laser") == ERR_INVALID_PARAMETER
		and career.repaint(Truck.COUNTERBALANCE, 1) == ERR_INVALID_PARAMETER
		and career.truck_kit(Truck.COUNTERBALANCE) == {"upgrades": [], "paint": 0}, "A rental truck has no upgrades and can't get any")
	_expect(career.buy_upgrade(Truck.COMPACT, "turbo") == ERR_INVALID_PARAMETER, "Unknown upgrades are refused")
	_set_cash(path, 1000)
	career = Career.new(path)
	_expect(career.error == OK and career.truck_kit(Truck.COMPACT).upgrades.size() == Economy.UPGRADES.size()
		and career.truck_kit(Truck.STARTER).upgrades.is_empty(), "Upgrades are saved with each truck")
	_expect(career.repaint(Truck.COMPACT, 2) == OK and career.cash() == 1000 - Economy.paint_price(Truck.COMPACT)
		and career.repaint(Truck.COMPACT, 2) == ERR_INVALID_PARAMETER and career.repaint(Truck.COMPACT, 4) == ERR_INVALID_PARAMETER,
		"A new colour costs the paint price once")
	_expect(career.buy_upgrade(Truck.STARTER, "blue_spot") == OK and career.repaint(Truck.STARTER, 3) == OK,
		"The Mini takes upgrades and paint of its own")
	career = Career.new(path)
	_expect(career.truck_kit(Truck.COMPACT).paint == 2 and career.truck_kit(Truck.STARTER) == {"upgrades": ["blue_spot"], "paint": 3},
		"Paint and upgrades survive a reload")
	# Trading the Mini in drops its upgrades and paint; the trade credit stays the same.
	save.load(path)
	state = save.get_value("career", "state")
	state.fleet = [Truck.STARTER]
	state.truck = Truck.STARTER
	state.cash = Career.COMPACT_PRICE - Career.MINI_TRADE
	state.garage.erase(Truck.COMPACT)
	save.set_value("career", "state", state)
	save.save(path)
	career = Career.new(path)
	_expect(career.buy_compact(true) == OK and career.cash() == 0 and career.truck_kit(Truck.STARTER).upgrades.is_empty()
		and not Career.new(path)._state.garage.has(Truck.STARTER), "A traded Mini takes its upgrades with it")
	for bad: Variant in [{Truck.COMPACT: {"upgrades": ["turbo"]}}, {Truck.COMPACT: {"upgrades": ["fork_laser", "fork_laser"]}},
			{Truck.COMPACT: {"paint": 9}}, {"compact": {}}, []]:
		state = save.get_value("career", "state")
		state.garage = bad
		save.set_value("career", "state", state)
		save.save(path)
		_expect(Career.new(path).error == ERR_INVALID_DATA, "A damaged garage is refused: %s" % str(bad))
	DirAccess.remove_absolute(path)


func _set_cash(path: String, cash: int) -> void:
	var save := ConfigFile.new()
	save.load(path)
	var state: Dictionary = save.get_value("career", "state")
	state.cash = cash
	save.set_value("career", "state", state)
	save.save(path)


func _check_rental() -> void:
	var path := _path + ".rental"
	_write_day(path, Contracts.REACH_DAY, 46, 0)
	var career := Career.new(path)
	var id := ""
	for offer_id: String in career.offers():
		if career.contract_for(offer_id).get("high_bay", false):
			id = offer_id
			break
	_expect(not id.is_empty(), "High bay work is offered on its unlock day")
	if id.is_empty():
		return
	_expect(not career.can_book(id) and career.quote(id, true).rental > 0, "Preview available with insufficient cash")
	_expect(career.accept(id, true) == ERR_UNAVAILABLE and career.cash() == 0, "An unaffordable rental changes nothing")
	_write_day(path, Contracts.REACH_DAY, 46, 1700)
	var game := await _open(path)
	game.select_contract(id)
	await process_frame
	await process_frame
	career = game.career
	var quote := career.quote(id)
	_expect(quote.truck == Truck.REACH and career.cash() == 1700, "Preview quotes rental without charging")
	_expect("Rent & start" in game.hud._action.text, "The button discloses rental before booking")
	game.start_or_restart()
	await process_frame
	await process_frame
	_expect(game.truck.profile_index == Truck.REACH and career.cash() == 1700 - quote.rental
		and not career.owns(Truck.REACH), "Paid shift spawns the rented truck without adding it to the fleet")
	_expect(career.accept(id, true) == OK and career.cash() == 1700 - quote.rental, "Booking retry cannot double-charge")
	await _close(game)
	game = await _open(path)
	_expect(game.truck.profile_index == Truck.REACH and game.career.quote(id) == quote, "Reopen uses the booked quote and truck")
	_expect(game.hud._action.text == "Start shift", "A saved rental starts without a second charge")
	game.start_or_restart()
	await process_frame
	await process_frame
	game._clock_out_shift()
	await process_frame
	var receipt := game.career.pending_invoice()
	_expect(receipt.rental == quote.rental and game.career.cash() == 1700 + receipt.net
		and receipt.callout == 0 and receipt.net == -quote.rental - quote.running - quote.transport,
		"Clocking out applies the rental, running and transport once")
	game._return_to_dispatch()
	await process_frame
	await process_frame
	_expect(game.truck.profile_index == Truck.STARTER, "Rental is returned after the shift")
	await _close(game)

	_write_day(path, Contracts.REACH_DAY, 46, 1700)
	var booked := Career.new(path)
	_expect(booked.accept(id, true) == OK, "Prepare a saved rental")
	game = await _open(path)
	var ordinary: String = game.career.offers()[0]
	game.hud._job_board.pressed.emit()
	await process_frame
	await process_frame
	var card: Button = game.hud._contract_buttons[0]
	for pressed: bool in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = card.get_global_rect().get_center()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = pressed
		root.push_input(mouse, true)
	await process_frame
	await process_frame
	var cash := 1700 - int(quote.rental)
	_expect(game.shift.contract.id == ordinary and game.hud._job_title.text == game.shift.contract.name
		and game.career.accepted() == id and game.career.cash() == cash
		and game.hud._action.text == "Start shift" and "already paid" in game.hud._job_warning.text,
		"Clicking another card updates the preview, label and rental warning before committing")
	game.hud._action.pressed.emit()
	await process_frame
	await process_frame
	_expect(game.phase == Dispatch.Phase.RUNNING and game.career.accepted() == ordinary
		and game.career.cash() == cash and game.career.quote(ordinary).rental == 0
		and Career.new(path).accepted() == ordinary,
		"Confirming a different card replaces the saved booking on the same day")
	await _close(game)
	for suffix: String in ["", ".options", ".record"]:
		DirAccess.remove_absolute(path + suffix)


func _open(path: String) -> Dispatch:
	var game := Main.instantiate() as Dispatch
	game.career_path = path
	game.options_path = path + ".options"
	game.best_path = path + ".record"
	root.add_child(game)
	await process_frame
	return game


func _close(game: Dispatch) -> void:
	root.remove_child(game)
	game.queue_free()
	await process_frame


func _write_day(path: String, day: int, seed_value: int, cash: int, legacy := false) -> void:
	var seen := {}
	var recent := []
	var board := JobBoard.generate(day, seed_value, [Truck.STARTER], false, seen, recent)
	if not legacy:
		for offer: Dictionary in board.values():
			Economy.price_offer(offer)
	var state := {"day": day, "cash": cash, "accepted": "", "receipts": [], "invoice_pending": false,
		"offers": board.keys(), "board_version": JobBoard.VERSION, "board_seed": seed_value,
		"seen_jobs": seen, "recent_jobs": recent, "board": board, "invoice_shift": {}}
	if not legacy:
		state.economy_version = Economy.VERSION
	var save := ConfigFile.new()
	save.set_value("career", "state", state)
	_expect(save.save(path) == OK, "Write deterministic economy save")


func _invoice(count: int, spoiled: int, bonus: int) -> Dictionary:
	return {"reason": "Clocked out", "delivered": count - spoiled, "total": count, "labour": 0,
		"bonus": bonus, "charges": 0, "net": 0, "losses": []}


func _expect(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failures += 1
