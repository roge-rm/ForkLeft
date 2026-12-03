extends SceneTree

## One two-crew shift at Juniper's yard, played three ways: you finish first and win the bonus,
## Holt finishes its loads and wins, and a restart replays Holt's run the same way.

const Main := preload("res://scenes/main.tscn")
const Career := preload("res://scripts/career.gd")
const JobBoard := preload("res://scripts/job_board.gd")
const Economy := preload("res://scripts/career_economy.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Rival := preload("res://scripts/rival.gd")
const Holt := preload("res://scripts/holt.gd")
const Truck := preload("res://scripts/truck.gd")

var _failures := 0
var _path := "user://two-crew-%d.cfg" % Time.get_ticks_usec()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var site := "juniper" if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	var found := _crew_board(site)
	_expect(not found.is_empty(), "Generated boards include a two-crew shift at %s" % site)
	if found.is_empty():
		quit(1)
		return
	var offer: Dictionary = found.board[found.id]
	var layout: Dictionary = Holt.CREW_SITES[site]
	_expect(offer.pickups.size() == Holt.CREW_LOADS and offer.crew_bonus > 0, "Two loads each and a priced bonus")
	for at: Vector3 in offer.pickups + offer.drops:
		for load: Dictionary in layout.plan:
			for holt_at: Vector3 in [load.pickup, load.bay]:
				_expect(absf(at.x - holt_at.x) > 1.6 or absf(at.z - holt_at.z) > 1.4, "Your loads are clear of Holt's")

	# You move both loads before Holt starts its second.
	var game := await _open(found, "won")
	_expect(game.holt != null and game.holt.crew and game.holt.stage == Rival.Stage.APPROACH,
		"Holt's truck starts with the shift")
	for index: int in game.shift.loads.size():
		Delivery.reset_body(game.shift.loads[index], offer.drops[index] + Vector3.UP * 0.002, false)
	await _until(game, func() -> bool: return game.phase == Dispatch.Phase.FINISHED, 20.0)
	var receipt := game.career.pending_invoice()
	_expect(receipt.get("crew") == Holt.WON and receipt.get("crew_bonus") == offer.crew_bonus,
		"Finishing first wins the two-crew bonus")
	var quote := Economy.equipment_quote(offer, Truck.STARTER, false)
	_expect(receipt.net == offer.callout + offer.rate * 2 + receipt.bonus + offer.crew_bonus - quote.running - quote.transport,
		"The bonus is its own line in the net pay")
	_expect(game.hud._clock.text.contains("Two-crew bonus"), "The invoice shows the bonus line")
	_expect(game.career.holt_record().crews_won == 1, "Your record counts the win")
	_close(game)

	# Holt moves both of its loads clean while you wait, twice, the same way each time.
	game = await _open(found, "lost")
	var holt := game.holt
	await _until(game, func() -> bool: return holt.stage in [Rival.Stage.DONE, Rival.Stage.FAILED], 400.0)
	var first_time := holt.finish_time
	var first_rest: Array = holt.pallets.map(func(load: RigidBody3D) -> Vector3: return load.position)
	_expect(holt.stage == Rival.Stage.DONE and holt.delivered == Holt.CREW_LOADS, "Holt delivers both loads")
	for index: int in holt.pallets.size():
		_expect(Delivery.is_ready(holt.pallets[index], holt.mast, layout.plan[index].bay),
			"Holt load %d is settled in its bay" % (index + 1))
	_expect(game.shift.loads.all(func(load: RigidBody3D) -> bool: return load.position.distance_to(
		offer.pickups[game.shift.loads.find(load)]) < 0.05), "Holt leaves your loads where they were")
	print("Holt finished in %.2f s with a %.1f s pause per load" % [first_time, holt.pause])
	game._set_paused(true)
	game._clock_out_shift()
	await _steps(4)
	_expect(game.phase == Dispatch.Phase.FINISHED, "Clocking out ends the shift")
	receipt = game.career.pending_invoice()
	_expect(receipt.get("crew") == Holt.LOST and receipt.get("crew_bonus") == 0 and receipt.get("holt_loads") == 2,
		"Holt wins when it moves more loads")
	_expect(game.career.holt_record().crews_lost == 1, "Your record counts the loss")
	_close(game)

	game = await _open(found, "lost")
	holt = game.holt
	await _until(game, func() -> bool: return holt.stage in [Rival.Stage.DONE, Rival.Stage.FAILED], 400.0)
	_expect(is_equal_approx(holt.finish_time, first_time), "A new start replays Holt's run")
	for index: int in holt.pallets.size():
		_expect(holt.pallets[index].position.distance_to(first_rest[index]) < 0.02, "Holt load %d lands the same" % (index + 1))
	_close(game)
	for suffix: String in ["won", "lost"]:
		for extra: String in ["", ".options", ".record"]:
			DirAccess.remove_absolute(_path + suffix + extra)
	if _failures == 0:
		print("Two-crew shift passed at %s: both sides can win, Holt delivers clean and replays the same." % site)
	quit(mini(_failures, 1))


## A generated board with a two-crew offer at the site, with its seed and day.
func _crew_board(site: String) -> Dictionary:
	for seed_value: int in range(1, 400):
		var day := Holt.CREW_DAY + seed_value % 4
		var board := JobBoard.generate(day, seed_value, [Truck.STARTER], false, {}, [])
		for id: String in board:
			if board[id].get("two_crew", false) and JobBoard.site_of(board[id]) == site:
				for offer: Dictionary in board.values():
					Economy.price_offer(offer)
				return {"board": board, "id": id, "day": day, "seed": seed_value}
	return {}


func _open(found: Dictionary, suffix: String) -> Dispatch:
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
	_expect(game.career.error == OK, "The two-crew career opens")
	game.select_contract(found.id)
	await _steps(3)
	game.start_or_restart()
	await _steps(3)
	_expect(game.phase == Dispatch.Phase.RUNNING and game.shift != null, "The two-crew shift starts")
	return game


func _close(game: Dispatch) -> void:
	root.remove_child(game)
	game.free()


func _until(game: Dispatch, done: Callable, seconds: float) -> void:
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
