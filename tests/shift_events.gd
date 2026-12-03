extends SceneTree

## Shift events: the roll, saving, the card line, the Rush add-on, the Fragile surprise,
## the Blocked aisle, the Misplaced pallet and the Safety walk.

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
const SafetyWalk := preload("res://scripts/safety_walk.gd")
# Cedar's rack rows on the floor, as x from, z from, x to, z to, for the walk's checks.
const RACKS := [Rect2(-4.25, -10.5, 2.1, 10.0), Rect2(2.15, -10.5, 2.1, 10.0), Rect2(2.15, 3.3, 2.1, 3.0)]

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
	var safety := 0
	var safety_ok := true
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
				elif event.id == "safety":
					safety += 1
					var key: String = "safety " + offer.family
					families[key] = families.get(key, 0) + 1
					safety_ok = safety_ok and JobBoard.site_of(offer) == JobBoard.CEDAR and _route_clear(offer, event.route) \
						and event.start >= JobBoard.SAFETY_START.x and event.length >= JobBoard.SAFETY_LENGTH.x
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
				pays_match = pays_match and JobBoard.event_pays(offer) == (event.id in ["rush", "safety"]) \
					and not offer.get("two_crew", false)
	var share := float(events) / offers
	print("events %d of %d offers (%.2f), rush %d, fragile %d, blocked %d, misplaced %d, safety %d"
		% [events, offers, share, rushes, fragiles, blocks, misplaced, safety])
	print(families)
	_expect(blocks > 0 and blocked_ok, "Blocked aisles roll only on Cedar floor work with another aisle open")
	_expect(misplaced > 0 and misplaced_ok, "Misplaced pallets roll only where a free floor spot is nearby")
	_expect(safety > 0 and safety_ok, "Safety walks roll only at Cedar, on loops clear of racks, closures and the shift's loads")
	_expect(same, "The same seed and day roll the same board and events")
	_expect(share > 0.22 and share < 0.40, "About one shift in three has an event")
	_expect(rushes > 0 and fragiles > 0 and pays_match, "Events roll, only Rush and Safety walk pay, never on two-crew shifts")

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
	_expect(game.hud._clock.text.contains("%d / %d delivered" % [count + 1, count + 1]), "The invoice counts the rush load")
	_close(game)
	game = await _reopen("b")
	_expect(game.phase == Dispatch.Phase.FINISHED and game.hud._clock.text.contains("%d / %d delivered" % [count + 1, count + 1]),
		"A reopened invoice counts the rush load")
	_close(game)

	# Rush load on a taken pickup: it waits out of the world until the spot is clear. A restart drops its paint.
	game = await _start(rush, "r")
	await _deliver(game, 0, ceili(count * 0.5))
	await _until(func() -> bool: return game.shift.rush_pending(), 3.0)
	var painted: int = game._markers.get_child_count()
	var blocker := StaticBody3D.new()
	blocker.collision_layer = 2
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	blocker.add_child(shape)
	game.add_child(blocker)
	blocker.global_position = event.pickup + Vector3.UP * 0.6
	await _steps(2)
	game.hud.rush_answered.emit(true)
	await _steps(3)
	var extra: Pallet = game.shift.loads[count]
	_expect(game.shift.rush_held and not extra.visible and extra.collision_layer == 0,
		"The rush load waits while its pickup is taken")
	_expect(game._markers.has_node("RushMarkers"), "The rush load's pickup and bay are painted")
	blocker.free()
	await _steps(3)
	_expect(not game.shift.rush_held and extra.visible and extra.collision_layer == 4
		and extra.global_position.distance_to(event.pickup) < 0.1, "It appears once the pickup is clear")
	game._pending_job = game.job_index
	game._pending_start = true
	await _steps(3)
	_expect(not game._markers.has_node("RushMarkers") and game._markers.get_child_count() == painted
		and game.shift.load_count() == count, "A restart takes the rush paint away")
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
	_expect(game.shift.base_complete() and game.shift.delivered < game.shift.load_count(),
		"The offer's loads count as all delivered for the turn credit")
	var graded := Economy.graded(offer)
	if graded:
		# Past the offer's target but inside the time the rush load added.
		_expect(game.shift.contract.target > offer.target + 5.0, "Taking the rush load adds to the target")
		game.elapsed = offer.target + 5.0
	game.shift.contacts = 0
	game.shift.drops = 0
	game._finish_shift("Clocked out")
	receipt = game.career.pending_invoice()
	_expect(receipt.total == count and receipt.delivered == count and receipt.get("event_note", "") != ""
		and receipt.get("stars", 0) >= (3 if graded else 1),
		"An undelivered rush load isn't graded against you")
	_expect(game.hud._clock.text.contains("%d / %d delivered" % [count, count]), "The invoice leaves out the undelivered rush load")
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
	await _safety_walk()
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


## Opens the career saved under the suffix again, as a restarted game would.
func _reopen(suffix: String) -> Dispatch:
	var game := Main.instantiate() as Dispatch
	game.career_path = _path + suffix
	game.options_path = _path + suffix + ".options"
	game.best_path = _path + suffix + ".record"
	root.add_child(game)
	game.controls.sound_enabled = false
	await _steps(3)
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
	_expect(told == "Load %d isn't in its bay. Look around %s." % [index + 1, lost.area]
		and game.shift.notice().kind == PaidShift.Notice.RADIO, "Dispatch radios which load and where to look")
	_expect(game.hud._notice_from.visible and game.hud._notice_from.text == "DISPATCH", "The notice reads as a radio call")
	_expect(game.hud._notice_panel.visible and game.hud._notice_text.text == told, "The HUD shows it")
	var signs := game._markers.find_children("*", "Label3D", true, false).filter(func(label: Label3D) -> bool:
		return label.text == "LOAD %d?" % (index + 1))
	var area := JobBoard.area_centre(lost.at)
	_expect(signs.size() == 1 and Vector2(signs[0].global_position.x, signs[0].global_position.z).distance_to(
		Vector2(area.x, area.z)) < 0.1, "A sign marks the area Dispatch names")
	var ring: Node3D = game._markers.get_node_or_null("MisplacedFound")
	var far: bool = game.truck.global_position.distance_to(lost.at) > PaidShift.FOUND_SEEN
	_expect(ring != null and (not ring.visible or not far) and game.shift.misplaced_found != far,
		"The ring on the load stays hidden until the truck is close")
	var toward: Vector3 = (offer.pickups[index] - lost.at) * Vector3(1, 0, 1)
	_expect(far, "The truck starts out of sight of the misplaced load")
	Delivery.reset_body(game.truck, lost.at + toward.normalized() * 3.2 + Vector3.UP * 0.45, false)
	# Jolt keeps the truck's old place unless the server gets the new one too.
	PhysicsServer3D.body_set_state(game.truck.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, game.truck.global_transform)
	await _steps(3)
	_expect(game.shift.misplaced_found and ring.visible, "The ring shows once the truck is near the load")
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


## True when every leg of the walk keeps clear of the racks, the closure's aisle and the shift's
## pickups, drops and stands.
func _route_clear(offer: Dictionary, route: Array) -> bool:
	var points: Array = offer.pickups + offer.drops
	var closed := LaneGraph.aisle_of(Vector3(offer.closure.x, 0, -5.0)) if offer.has("closure") else ""
	for index: int in route.size():
		var from: Vector3 = route[index]
		var to: Vector3 = route[(index + 1) % route.size()]
		for step: int in 41:
			var at := from.lerp(to, step / 40.0)
			if not _walkable(at, closed):
				return false
			if points.any(func(point: Vector3) -> bool: return Vector2(point.x, point.z).distance_to(
					Vector2(at.x, at.z)) < JobBoard.SAFETY_CLEAR - 0.01):
				return false
	return true


## Outside every rack row by the inspector's half width, out of the closed aisle and on Cedar's floor.
func _walkable(at: Vector3, closed: String) -> bool:
	for rack: Rect2 in RACKS:
		if rack.grow(0.25).has_point(Vector2(at.x, at.z)):
			return false
	return absf(at.x) < 9.6 and at.z > -12.0 and at.z < 10.0 and (closed.is_empty() or LaneGraph.aisle_of(at) != closed)


## Safety walk: the inspector walks the loop and never through a rack or another body, a fast pass
## near them is one fine however long it lasts, a slow pass is none, contact is an incident,
## and a clean walk is a credit. Both show on the invoice.
func _safety_walk() -> void:
	var found := _find("safety")
	_expect(not found.is_empty(), "A board with a Safety walk can be found")
	if found.is_empty():
		return
	var offer: Dictionary = found.board[found.id]
	var walk_event: Dictionary = offer.event
	var game := await _open(found, "i", false)
	_expect(game.career.contract_for(found.id).event == walk_event, "A reopened career keeps the Safety walk")
	_expect(game.hud._job_event.visible, "The card says Possible extra work for a Safety walk")
	game.start_or_restart()
	await _steps(3)
	var walk: SafetyWalk = game.shift.safety_walk
	_expect(walk != null and not walk.inspector.visible and walk.state == "", "The inspector waits for the walk's start")
	# Park the truck clear of the loop and bring the walk forward.
	var ride: float = Truck.PROFILES[Truck.STARTER].get("ride_height", 0.407)
	Delivery.reset_body(game.truck, Vector3(-4.0, ride, 6.2), true)
	walk.start = game.shift._clock + 0.2
	walk.length = 200.0
	await _until(func() -> bool: return walk.state == "walking", 2.0)
	_expect(walk.inspector.visible and game.shift.notice().get("kind") == PaidShift.Notice.RADIO
		and game.shift.notice().text.begins_with("Safety walk on the floor"), "Dispatch radios the start of the walk")
	var space := game.get_world_3d().direct_space_state
	var probe := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = 0.22
	body.height = 1.7
	probe.shape = body
	probe.exclude = [game.truck.get_rid()]
	var clear := true
	var corners := 0
	var last_next := walk._next
	for frame: int in roundi(52.0 * 60.0):
		await physics_frame
		var at := walk.inspector.global_position
		probe.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.9)
		if not _walkable(at, "") or not space.intersect_shape(probe, 4).is_empty():
			clear = false
		if walk._next != last_next:
			corners += 1
			last_next = walk._next
	_expect(clear, "The inspector stays out of racks, walls and loads")
	_expect(corners >= walk.route.size(), "The inspector walks the whole loop")
	_expect(walk.incidents == 0, "A parked truck draws no write-ups")

	# A slow pass alongside: no fine.
	await _pass(game, walk, 0.8)
	_expect(walk.incidents == 0, "A slow pass near the inspector is no incident")
	# A fast pass: one fine, however long it is in range.
	await _pass(game, walk, 2.6)
	var told: Array = game.shift._notices.filter(func(notice: Dictionary) -> bool:
		return notice.kind == PaidShift.Notice.RADIO and notice.text.begins_with("Inspector caught you speeding"))
	_expect(walk.incidents == 1 and told.size() == 1, "A fast pass near the inspector is one incident and one radio call")
	# Contact once the cooldown is over.
	await _steps(roundi(SafetyWalk.COOLDOWN * 60.0) + 5)
	Delivery.reset_body(game.truck, walk.inspector.global_position + Vector3(0, ride, 0.9), true)
	await _until(func() -> bool: return walk.incidents == 2, 1.0)
	_expect(walk.incidents == 2, "Contact with the inspector is an incident")
	_expect(not RACKS.any(func(rack: Rect2) -> bool:
		return rack.has_point(Vector2(walk.inspector.global_position.x, walk.inspector.global_position.z))),
		"Stepping aside keeps the inspector out of the racks")
	Delivery.reset_body(game.truck, Vector3(-4.0, ride, 6.2), true)
	var count: int = offer.pickups.size()
	await _deliver(game, 0, count)
	await _until(func() -> bool: return game.phase == Dispatch.Phase.FINISHED, 20.0)
	var receipt := game.career.pending_invoice()
	var quote := Economy.equipment_quote(offer, Truck.STARTER, false)
	_expect(receipt.get("event_label") == "Safety walk fines" and receipt.get("event_pay") == -2 * SafetyWalk.FINE
		and receipt.get("event_note") == "2 incidents", "The fines are their own invoice line")
	_expect(receipt.net == offer.callout + count * offer.rate + receipt.bonus - quote.running - quote.transport
		- 2 * SafetyWalk.FINE, "Fines come off the net pay")
	_expect(game.hud._clock.text.contains("Safety walk fines"), "The invoice shows the fines")
	_close(game)

	# A clean walk: the credit.
	game = await _start(found, "j")
	walk = game.shift.safety_walk
	Delivery.reset_body(game.truck, Vector3(-4.0, ride, 6.2), true)
	walk.start = game.shift._clock + 0.2
	walk.length = 3.0
	await _until(func() -> bool: return walk.state == "done", 5.0)
	_expect(walk.state == "done" and not walk.inspector.visible, "The inspector leaves when the walk is over")
	await _deliver(game, 0, count)
	await _until(func() -> bool: return game.phase == Dispatch.Phase.FINISHED, 20.0)
	receipt = game.career.pending_invoice()
	_expect(receipt.get("event_label") == "Safety walk credit" and receipt.get("event_pay") == SafetyWalk.CREDIT,
		"A clean walk is a credit on the invoice")
	_expect(receipt.net == offer.callout + count * offer.rate + receipt.bonus - quote.running - quote.transport
		+ SafetyWalk.CREDIT, "The credit adds to the net pay")
	_expect(game.hud._clock.text.contains("Safety walk credit"), "The invoice shows the credit")
	_close(game)


## Drives the truck past the inspector at `speed`, 1.4 m off their line, without touching anything else.
func _pass(game: Dispatch, walk: SafetyWalk, speed: float) -> void:
	var truck: RigidBody3D = game.truck
	var lane: Vector3 = (walk.route[walk._next] - walk._line).normalized()
	var side := Vector3(-lane.z, 0, lane.x)
	var from: Vector3 = walk.inspector.global_position - lane * 4.5 + side * 1.4
	var layer := truck.collision_layer
	var mask := truck.collision_mask
	truck.collision_layer = 0
	truck.collision_mask = 0
	truck.gravity_scale = 0.0
	var heading := atan2(-lane.x, -lane.z)
	Delivery.reset_body(truck, from + Vector3.UP * 0.6, false, heading)
	for frame: int in roundi(9.0 / speed * 60.0):
		truck.linear_velocity = lane * speed
		truck.angular_velocity = Vector3.ZERO
		await physics_frame
	Delivery.reset_body(truck, Vector3(-4.0, 0.407, 6.2), true)
	truck.collision_layer = layer
	truck.collision_mask = mask
	truck.gravity_scale = 1.0
