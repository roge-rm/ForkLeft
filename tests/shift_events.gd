extends SceneTree

## Shift events: the roll, saving, the card line, the Rush add-on and the Fragile surprise.

const Main := preload("res://scenes/main.tscn")
const Career := preload("res://scripts/career.gd")
const JobBoard := preload("res://scripts/job_board.gd")
const Economy := preload("res://scripts/career_economy.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Pallet := preload("res://scripts/pallet.gd")
const PaidShift := preload("res://scripts/paid_shift.gd")
const Truck := preload("res://scripts/truck.gd")

var _failures := 0
var _path := "user://shift-events-%d.cfg" % Time.get_ticks_usec()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var offers := 0
	var events := 0
	var rushes := 0
	var fragiles := 0
	var same := true
	var pays_match := true
	for seed_value: int in range(1, 31):
		for day: int in range(1, 11):
			var first := JobBoard.generate(day, seed_value, [Truck.STARTER], false, {}, [])
			var again := JobBoard.generate(day, seed_value, [Truck.STARTER], false, {}, [])
			same = same and first.hash() == again.hash()
			for offer: Dictionary in first.values():
				offers += 1
				var event := JobBoard.event_of(offer)
				if event.is_empty():
					continue
				events += 1
				rushes += 1 if event.id == "rush" else 0
				fragiles += 1 if event.id == "fragile" else 0
				pays_match = pays_match and JobBoard.event_pays(offer) == (event.id == "rush") \
					and not offer.get("two_crew", false)
	var share := float(events) / offers
	print("events %d of %d offers (%.2f), rush %d, fragile %d" % [events, offers, share, rushes, fragiles])
	_expect(same, "The same seed and day roll the same board and events")
	_expect(share > 0.22 and share < 0.40, "About one shift in three has an event")
	_expect(rushes > 0 and fragiles > 0 and pays_match, "Both types roll, only Rush pays, never on two-crew shifts")

	var rush := _find("rush")
	var fragile := _find("fragile")
	_expect(not rush.is_empty() and not fragile.is_empty(), "Boards with each event can be found")
	if rush.is_empty() or fragile.is_empty():
		quit(1)
		return

	# Saving: the booked offer, a restart and a reopened career keep the event; old offers have none.
	var offer: Dictionary = rush.board[rush.id]
	var event: Dictionary = offer.event
	var game := await _open(rush, "a", false)
	_expect(game.career.contract_for(rush.id).event == event, "A reopened career keeps the event")
	_expect(game.hud._job_event.visible, "The card says Possible extra work for a pay event")
	var plain := offer.duplicate(true)
	plain.erase("event")
	_expect(not JobBoard.event_pays(plain) and JobBoard.event_of(plain).is_empty(), "An offer without an event has none")
	_close(game)
	var saved := ConfigFile.new()
	saved.load(_path + "a")
	var state: Dictionary = saved.get_value("career", "state")
	state.board[rush.id].erase("event")
	saved.set_value("career", "state", state)
	saved.save(_path + "old")
	var old := Career.new(_path + "old")
	_expect(old.error == OK and JobBoard.event_of(old.contract_for(rush.id)).is_empty(), "A save with no event loads")

	# Rush accepted: another load, more time, overtime on its own invoice line.
	game = await _start(rush, "b")
	var count: int = offer.pickups.size()
	var deadline: float = offer.deadline
	_expect(not game.shift.rush_pending(), "No rush offer at the start")
	await _deliver(game, 0, ceili(count * 0.5))
	await _until(func() -> bool: return game.shift.rush_pending(), 3.0)
	_expect(game.shift.rush_pending() and game.hud._rush_panel.visible, "The dispatcher offers the load about half way")
	var accept: Button = game.hud._rush_panel.find_children("*", "Button", true, false)[0]
	_expect(accept.size.y >= 40.0 and accept.text.begins_with("Accept"), "Accept is a full-size button")
	accept.pressed.emit()
	await _steps(3)
	_expect(game.shift.load_count() == count + 1 and game.shift.loads.size() == count + 1, "Accepting adds one load")
	_expect(game.shift.contract.deadline == deadline + PaidShift.RUSH_TIME, "Accepting adds minutes")
	_expect(game.shift.contract.drops[count] == event.drop and game.shift.loads[count].global_position.distance_to(event.pickup) < 0.5,
		"The new load waits at its pickup")
	_expect(game.career.contract_for(rush.id).pickups.size() == count, "The saved offer keeps its loads")
	await _deliver(game, 0, count + 1)
	await _until(func() -> bool: return game.phase == Dispatch.Phase.FINISHED, 20.0)
	var receipt := game.career.pending_invoice()
	var premium: int = game.shift.rush_rate() - offer.rate
	_expect(receipt.get("event_label") == "Rush load overtime" and receipt.get("event_pay") == premium and premium > 0,
		"Overtime is its own invoice line")
	_expect(receipt.delivered == count + 1 and receipt.total == count + 1 and receipt.labour == (count + 1) * offer.rate,
		"All loads count")
	var quote := Economy.equipment_quote(offer, Truck.STARTER, false)
	_expect(receipt.net == offer.callout + (count + 1) * offer.rate + premium + receipt.bonus - quote.running - quote.transport,
		"Overtime adds to the net pay")
	_expect(game.hud._clock.text.contains("Rush load overtime"), "The invoice shows the line")
	_close(game)

	# Rush declined with the key: nothing changes.
	game = await _start(rush, "c")
	await _deliver(game, 0, ceili(count * 0.5))
	await _until(func() -> bool: return game.shift.rush_pending(), 3.0)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_N
	key.pressed = true
	game._unhandled_key_input(key)
	await _steps(3)
	_expect(not game.shift.rush_pending() and game.shift.load_count() == count and game.shift.contract.deadline == deadline,
		"Declining adds nothing")
	await _deliver(game, 0, count)
	await _until(func() -> bool: return game.phase == Dispatch.Phase.FINISHED, 20.0)
	receipt = game.career.pending_invoice()
	_expect(receipt.get("event_note") == "Declined" and receipt.get("event_pay") == 0 and receipt.total == count
		and receipt.delivered == count and receipt.get("stars", 0) >= 2, "Declining costs no pay, grade or standing")
	_expect(receipt.net == offer.callout + count * offer.rate + receipt.bonus - quote.running - quote.transport,
		"Declined net is the plain quote")
	_close(game)

	# Rush accepted and never delivered: no grade or standing penalty for the missing load.
	game = await _start(rush, "d")
	await _deliver(game, 0, ceili(count * 0.5))
	await _until(func() -> bool: return game.shift.rush_pending(), 3.0)
	game.hud.rush_answered.emit(true)
	await _steps(3)
	await _deliver(game, 0, count)
	game.shift.loads[count].global_position = Vector3(-40, 5, 0)
	game.shift.loads[count].freeze = true
	await _steps(3)
	game._finish_shift("Clocked out")
	receipt = game.career.pending_invoice()
	_expect(receipt.total == count and receipt.get("event_note", "") != "" and receipt.get("stars", 0) >= 1,
		"An undelivered rush load isn't graded against you")
	_close(game)

	# Fragile surprise: told which load, written off on a hard drop, no extra pay.
	var surprise: Dictionary = fragile.board[fragile.id].event
	game = await _open(fragile, "e", false)
	_expect(not game.hud._job_event.visible, "The card says nothing for an event that can't pay")
	game.start_or_restart()
	await _steps(3)
	await _until(func() -> bool: return not game.shift.notice().is_empty(), 3.0)
	var told: String = game.shift.notice().get("text", "")
	_expect(told.contains("Load %d is fragile" % (surprise.load + 1)), "The notice names the load")
	_expect(game.hud._notice_panel.visible and game.hud._notice_text.text == told, "The HUD shows it")
	var loads: Array[Pallet] = game.shift.loads
	var other: int = 1 - int(surprise.load) if loads.size() == 2 else (int(surprise.load) + 1) % loads.size()
	_expect(loads[surprise.load].damage_speed < loads[other].damage_speed, "Only that load is fragile")
	for index: int in [surprise.load, other]:
		var load: Pallet = loads[index]
		Delivery.reset_body(load, Vector3(load.global_position.x, 0.08, load.global_position.z), false)
	await _steps(120)
	_expect(loads[surprise.load].cargo_damaged and not loads[other].cargo_damaged, "A hard drop writes off the fragile load only")
	await _deliver(game, 0, loads.size())
	await _until(func() -> bool: return game.phase == Dispatch.Phase.FINISHED, 20.0)
	receipt = game.career.pending_invoice()
	_expect(receipt.get("event_label") == "Fragile load" and receipt.event_pay == 0
		and receipt.event_note.contains("written off") and receipt.charges > 0, "The invoice notes the fragile load")
	_close(game)
	print("shift_events: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


## A board from the generator with one offer carrying the wanted event, priced as the career would.
func _find(kind: String) -> Dictionary:
	for seed_value: int in range(1, 120):
		var day := 2 + seed_value % 5
		var board := JobBoard.generate(day, seed_value, [Truck.STARTER], false, {}, [])
		for id: String in board:
			var offer: Dictionary = board[id]
			if JobBoard.event_of(offer).get("id") == kind \
					and _clean(offer):
				for each: Dictionary in board.values():
					Economy.price_offer(each)
				return {"board": board, "id": id, "day": day, "seed": seed_value}
	return {}


func _clean(offer: Dictionary) -> bool:
	return offer.pickups.size() >= 2 and offer.get("yard", false) == false and not offer.has("closure") \
		and offer.pickups.all(func(at: Vector3) -> bool: return at.y == 0.0)


func _open(found: Dictionary, suffix: String, start: bool) -> Dispatch:
	var board: Dictionary = found.board
	var seen := {}
	for offer: Dictionary in board.values():
		seen[offer.signature] = true
	var state := {"day": found.day, "cash": 0, "accepted": "", "receipts": [], "invoice_pending": false,
		"economy_version": Economy.VERSION, "save_version": Career.SAVE_VERSION, "clients": {}, "messages": [],
		"board_version": Career.BOARD_VERSION, "board_seed": found.seed, "seen_jobs": seen, "recent_jobs": [],
		"board": board.duplicate(true), "offers": board.keys(), "invoice_shift": {}}
	var save := ConfigFile.new()
	save.set_value("career", "state", state)
	save.save(_path + suffix)
	var game := Main.instantiate() as Dispatch
	game.career_path = _path + suffix
	game.options_path = _path + suffix + ".options"
	game.best_path = _path + suffix + ".record"
	root.add_child(game)
	game.controls.sound_enabled = false
	await _steps(3)
	_expect(game.career.error == OK, "The career opens")
	game.select_contract(found.id)
	await _steps(3)
	if start:
		game.start_or_restart()
		await _steps(3)
		_expect(game.phase == Dispatch.Phase.RUNNING and game.shift != null, "The shift starts")
	return game


func _start(found: Dictionary, suffix: String) -> Dispatch:
	return await _open(found, suffix, true)


## Puts loads from..to-1 on their bays.
func _deliver(game: Dispatch, from: int, to: int) -> void:
	for index: int in range(from, mini(to, game.shift.loads.size())):
		if game.shift._status[index] == PaidShift.LoadStatus.ACCEPTED:
			continue
		Delivery.reset_body(game.shift.loads[index], game.shift.contract.drops[index] + Vector3.UP * 0.002, false)
		var landed := func() -> bool:
			return game.shift._status[index] == PaidShift.LoadStatus.ACCEPTED or game.phase != Dispatch.Phase.RUNNING
		await _until(landed, 3.0)


func _close(game: Dispatch) -> void:
	root.remove_child(game)
	game.free()


func _until(done: Callable, seconds: float) -> void:
	for step: int in roundi(seconds * 60.0):
		if done.call():
			return
		await physics_frame


func _steps(count: int) -> void:
	for index: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
