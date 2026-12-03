extends SceneTree

## Shift events: the roll, saving, the card line, the Rush add-on, the Fragile surprise,
## the Blocked aisle and the Misplaced pallet.

const Main := preload("res://scenes/main.tscn")
const Career := preload("res://scripts/career.gd")
const JobBoard := preload("res://scripts/job_board.gd")
const Economy := preload("res://scripts/career_economy.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Pallet := preload("res://scripts/pallet.gd")
const PaidShift := preload("res://scripts/paid_shift.gd")
const Truck := preload("res://scripts/truck.gd")
const LaneGraph := preload("res://scripts/lane_graph.gd")

var _failures := 0
var _path := "user://shift-events-%d.cfg" % Time.get_ticks_usec()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var offers := 0
	var events := 0
	var rushes := 0
	var fragiles := 0
	var blocks := 0
	var misplaced := 0
	var blocked_ok := true
	var misplaced_ok := true
	var families := {}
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
				if event.id in ["blocked", "misplaced"]:
					var key: String = event.id + " " + offer.family
					families[key] = families.get(key, 0) + 1
				var points: Array = offer.pickups + offer.drops
				if event.id == "blocked":
					blocks += 1
					blocked_ok = blocked_ok and offer.family in JobBoard.BLOCKED_FAMILIES \
						and JobBoard.site_of(offer) == JobBoard.CEDAR \
						and not points.any(func(at: Vector3) -> bool: return LaneGraph.aisle_of(at) == event.aisle) \
						and LaneGraph.reachable(event.aisle, offer.start, points) \
						and LaneGraph.aisle_of(event.at) == event.aisle
				elif event.id == "misplaced":
					misplaced += 1
					var pickup: Vector3 = offer.pickups[event.load]
					var spot: Vector3 = event.at
					var test := offer.duplicate()
					test.pickups = offer.pickups + [spot]
					misplaced_ok = misplaced_ok and spot not in points and spot.y == 0.0 and pickup.y == 0.0 \
						and spot.distance_to(pickup) >= JobBoard.MISPLACED_RANGE.x \
						and spot.distance_to(pickup) <= JobBoard.MISPLACED_RANGE.y \
						and JobBoard._clear_positions(test) and JobBoard.site_of(offer) in [JobBoard.CEDAR, JobBoard.JUNIPER]
				pays_match = pays_match and JobBoard.event_pays(offer) == (event.id == "rush") \
					and not offer.get("two_crew", false)
	var share := float(events) / offers
	print("events %d of %d offers (%.2f), rush %d, fragile %d, blocked %d, misplaced %d"
		% [events, offers, share, rushes, fragiles, blocks, misplaced])
	print(families)
	_expect(blocks > 0 and blocked_ok, "Blocked aisles roll only on Cedar floor work with another aisle open")
	_expect(misplaced > 0 and misplaced_ok, "Misplaced pallets roll only where a free floor spot is nearby")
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
	await _blocked_aisle()
	await _misplaced_pallet()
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


## Blocked aisle: closes after the first delivery, waits while the truck is in it, the other aisles
## still join every pickup and drop, and the shift finishes as normal.
func _blocked_aisle() -> void:
	var found := _find("blocked")
	_expect(not found.is_empty(), "A board with a Blocked aisle can be found")
	if found.is_empty():
		return
	var offer: Dictionary = found.board[found.id]
	var block: Dictionary = offer.event
	var game := await _open(found, "f", false)
	_expect(game.career.contract_for(found.id).event == block, "A reopened career keeps the Blocked aisle")
	_expect(not game.hud._job_event.visible, "The card says nothing for a Blocked aisle")
	for index: int in offer.pickups.size():
		var route := LaneGraph.path(offer.pickups[index], offer.drops[index], block.aisle)
		var through := route.any(func(at: Vector3) -> bool: return LaneGraph.aisle_of(at) == block.aisle)
		_expect(not route.is_empty() and not through, "Load %d still has a route around the closed aisle" % (index + 1))
	game.start_or_restart()
	await _steps(3)
	var count: int = offer.pickups.size()
	# The truck parked on the closure line keeps the aisle open.
	var ride: float = Truck.PROFILES[Truck.STARTER].get("ride_height", 0.407)
	Delivery.reset_body(game.truck, block.at + Vector3(0, ride, 1.0), true)
	await _deliver(game, 0, 1)
	await _steps(30)
	_expect(not game.shift.aisle_closed(), "The aisle waits while the truck is in it")
	Delivery.reset_body(game.truck, offer.start, false, offer.get("heading", 0.0))
	await _until(func() -> bool: return game.shift.aisle_closed(), 3.0)
	_expect(game.shift.aisle_closed(), "The aisle closes once the truck is clear")
	var told: Array = game.shift._notices.map(func(notice: Dictionary) -> String: return notice.text).filter(
		func(text: String) -> bool: return text.contains(block.aisle + " aisle") and text.contains("closed"))
	_expect(told.size() == 1, "Dispatch says which aisle is closed")
	await _steps(3)
	var space := game.get_world_3d().direct_space_state
	var span: Vector2 = LaneGraph.CEDAR_AISLES[block.aisle]
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(span.x + 0.3, 0.5, block.at.z + 2.0), Vector3(span.x + 0.3, 0.5, block.at.z - 2.0), 1))
	_expect(not hit.is_empty() and hit.collider == game.shift.aisle_block, "The block closes the aisle wall to rack")
	hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(span.y - 0.3, 0.5, block.at.z + 2.0), Vector3(span.y - 0.3, 0.5, block.at.z - 2.0), 1))
	_expect(not hit.is_empty() and hit.collider == game.shift.aisle_block, "The block reaches the rack side")
	await _deliver(game, 1, count)
	await _until(func() -> bool: return game.phase == Dispatch.Phase.FINISHED, 20.0)
	var receipt := game.career.pending_invoice()
	var quote := Economy.equipment_quote(offer, Truck.STARTER, false)
	_expect(receipt.get("event_label") == "Blocked aisle" and receipt.get("event_pay") == 0
		and receipt.get("event_note") == "Worked around it", "The invoice notes the Blocked aisle")
	_expect(receipt.delivered == count and receipt.net == offer.callout + count * offer.rate + receipt.bonus
		- quote.running - quote.transport, "A Blocked aisle pays as normal")
	_close(game)
	# A restart opens the aisle again.
	game = await _start(found, "g")
	_expect(not game.shift.aisle_closed() and game.shift.event() == block, "A restart starts with the aisle open")
	_close(game)


## Misplaced pallet: the load starts at the event's spot, Dispatch and a marker point to it, and
## delivering it finishes the shift as normal. A restart puts it back in the same wrong spot.
func _misplaced_pallet() -> void:
	var found := _find("misplaced")
	_expect(not found.is_empty(), "A board with a Misplaced pallet can be found")
	if found.is_empty():
		return
	var offer: Dictionary = found.board[found.id]
	var lost: Dictionary = offer.event
	var index: int = lost.load
	var game := await _open(found, "h", false)
	_expect(game.career.contract_for(found.id).event == lost, "A reopened career keeps the Misplaced pallet")
	game.start_or_restart()
	await _steps(3)
	var load: Pallet = game.shift.loads[index]
	_expect(load.global_position.distance_to(lost.at) < 0.3
		and load.global_position.distance_to(offer.pickups[index]) > 1.5, "The load starts in the wrong spot")
	await _until(func() -> bool: return not game.shift.notice().is_empty(), 3.0)
	var told: String = game.shift.notice().get("text", "")
	_expect(told == "Dispatch: Load %d isn't in its bay. Look around %s." % [index + 1, lost.area],
		"Dispatch says which load and where to look")
	_expect(game.hud._notice_panel.visible and game.hud._notice_text.text == told, "The HUD shows it")
	var signs := game._markers.find_children("*", "Label3D", true, false).filter(func(label: Label3D) -> bool:
		return label.text == "LOAD %d?" % (index + 1))
	_expect(signs.size() == 1 and Vector2(signs[0].global_position.x, signs[0].global_position.z).distance_to(
		Vector2(lost.at.x, lost.at.z)) < 0.1, "A sign marks the misplaced load")
	game.start_or_restart()
	await _steps(3)
	_expect(game.shift.loads[index].global_position.distance_to(lost.at) < 0.3, "A restart puts it in the same spot")
	var count: int = offer.pickups.size()
	await _deliver(game, 0, count)
	await _until(func() -> bool: return game.phase == Dispatch.Phase.FINISHED, 20.0)
	var receipt := game.career.pending_invoice()
	var quote := Economy.equipment_quote(offer, Truck.STARTER, false)
	_expect(receipt.get("event_label") == "Misplaced pallet" and receipt.get("event_pay") == 0
		and receipt.get("event_note") == "Load %d found" % (index + 1), "The invoice notes the found load")
	_expect(receipt.delivered == count and receipt.net == offer.callout + count * offer.rate + receipt.bonus
		- quote.running - quote.transport, "A Misplaced pallet pays as normal")
	_close(game)
