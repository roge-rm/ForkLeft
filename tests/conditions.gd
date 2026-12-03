extends SceneTree

## Shift conditions: the night and rain roll, saving, the card, the night premium on the invoice
## and the light budget for night shifts at every site.

const Main := preload("res://scenes/main.tscn")
const Career := preload("res://scripts/career.gd")
const JobBoard := preload("res://scripts/job_board.gd")
const Economy := preload("res://scripts/career_economy.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const PaidShift := preload("res://scripts/paid_shift.gd")
const Truck := preload("res://scripts/truck.gd")
const Venues := preload("res://scripts/venue_catalogue.gd")
const NightLighting := preload("res://art/kit/night_lighting.gd")
const TruckLights := preload("res://art/kit/truck_lights.gd")
const MAX_LIGHTS := 4
const SITES := [JobBoard.CEDAR, JobBoard.JUNIPER, JobBoard.ALDER, JobBoard.WILLOW, Venues.PINE, Venues.RIVERBEND,
	Venues.NORTHLINE, Venues.FOUNDRY, Venues.GRANITE, Venues.MERIDIAN, Venues.REDSTONE, Venues.PORT_MASON]

var _failures := 0
var _path := "user://conditions-%d.cfg" % Time.get_ticks_usec()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_roll()
	_saving()
	await _night_shift()
	await _lights()
	await _day_after_night()
	await _holt_night()
	for suffix: String in ["a", "b", "c", "d"]:
		for extra: String in ["", ".options", ".record"]:
			DirAccess.remove_absolute(_path + suffix + extra)
	print("conditions: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


func _roll() -> void:
	var fleet := [Truck.STARTER, Truck.COMPACT, Truck.REACH, Truck.PNEUMATIC, Truck.ROUGH_NIMBLE]
	var same := true
	var gated := true
	var counts := {}
	var late := 0
	var late_outdoor := 0
	for seed_value: int in range(1, 41):
		for day: int in range(1, 25):
			var first := JobBoard.generate(day, seed_value, fleet, false, {}, [])
			var again := JobBoard.generate(day, seed_value, fleet, false, {}, [])
			same = same and first.hash() == again.hash()
			for offer: Dictionary in first.values():
				var condition := JobBoard.condition_of(offer)
				counts[condition] = counts.get(condition, 0) + 1
				if day >= JobBoard.NIGHT_DAY:
					late += 1
				if day >= JobBoard.RAIN_DAY and JobBoard.site_of(offer) in JobBoard.RAIN_SITES:
					late_outdoor += 1
				if JobBoard.is_night(offer) and day < JobBoard.NIGHT_DAY:
					gated = false
				if JobBoard.is_rain(offer) and (day < JobBoard.RAIN_DAY or JobBoard.site_of(offer) not in JobBoard.RAIN_SITES):
					gated = false
				if offer.has("condition") and offer.condition == JobBoard.DAY:
					gated = false
	var nights: int = counts.get(JobBoard.NIGHT, 0) + counts.get(JobBoard.NIGHT_RAIN, 0)
	var rains: int = counts.get(JobBoard.RAIN, 0) + counts.get(JobBoard.NIGHT_RAIN, 0)
	print("conditions roll: %s, night %.2f of offers from day %d, rain %.2f of outdoor offers from day %d" % [
		JSON.stringify(counts), float(nights) / late, JobBoard.NIGHT_DAY, float(rains) / late_outdoor, JobBoard.RAIN_DAY])
	_expect(same, "The roll is the same for the same seed and day")
	_expect(gated, "Night only from Day 8, rain only from Day 10 at outdoor sites, day is never saved")
	_expect(float(nights) / late > 0.12 and float(nights) / late < 0.28, "About one shift in five is a night shift")
	_expect(rains > 0, "Rain rolls at outdoor sites")
	for contract: Dictionary in Contracts.BOOK.values():
		_expect(JobBoard.condition_of(contract) == JobBoard.DAY, "Authored work is day work: " + str(contract.get("id")))


## Night premium priced with the offer, saved with a booking and absent from old offers.
func _saving() -> void:
	var found := _find(JobBoard.CEDAR, JobBoard.NIGHT)
	var offer: Dictionary = found.board[found.id]
	var quoted: int = offer.callout + offer.rate * offer.pickups.size()
	_expect(offer.condition_pay == roundi(quoted * 0.15 / 10.0) * 10 and offer.condition_pay > 0,
		"Night pays 15% of the quoted gross")
	_expect(Economy.condition_pay(offer, offer.pickups.size()) == offer.condition_pay
		and Economy.condition_pay(offer, offer.pickups.size() + 1) == offer.condition_pay
		and Economy.condition_pay(offer, 0) == 0, "The premium follows loads delivered and stops at the offer's own")
	_save(found, "a")
	var career := Career.new(_path + "a")
	_expect(career.error == OK and career.accept(found.id) == OK, "A night shift books")
	var reopened := Career.new(_path + "a")
	var saved := reopened.contract_for(found.id)
	_expect(reopened.error == OK and reopened.accepted() == found.id and JobBoard.is_night(saved)
		and saved.condition_pay == offer.condition_pay, "A booked night shift keeps its condition and premium")
	# An offer from before conditions: no condition, no premium, still a valid board.
	var old := found.duplicate(true)
	for each: Dictionary in old.board.values():
		each.erase("condition")
		each.erase("condition_pay")
	_save(old, "b")
	var before := Career.new(_path + "b")
	var plain := before.contract_for(found.id)
	_expect(before.error == OK and JobBoard.condition_of(plain) == JobBoard.DAY and Economy.condition_pay(plain, 3) == 0,
		"Old offers load as day shifts")
	var bad := found.duplicate(true)
	bad.board[found.id].condition = "fog"
	_save(bad, "c")
	_expect(Career.new(_path + "c").error != OK, "An unknown condition is not a valid save")


## A night shift: the card, the lights, the invoice line and settlement.
func _night_shift() -> void:
	var found := _find(JobBoard.CEDAR, JobBoard.NIGHT)
	var offer: Dictionary = found.board[found.id]
	var game := await _open(found, "d")
	_expect(game.hud._job_condition.visible and game.hud._condition_text.text.begins_with("Night shift")
		and game.hud._condition_text.text.contains(Economy.money(offer.condition_pay)) and game.hud._condition_icon.night,
		"The card shows Night with the premium")
	var listed := false
	for button: Button in game.hud._contract_buttons:
		listed = listed or (button.visible and _texts(button).contains("· Night"))
	_expect(listed, "The board list says Night")
	game.start_or_restart()
	await _steps(3)
	var quote: Dictionary = game.shift.quote
	_expect(game.truck.get_node(NodePath(TruckLights.NODE)).visible, "The truck lights are on")
	_expect(_count_lights(game) <= MAX_LIGHTS, "No more than four lights at Cedar")
	var count: int = game.shift.load_count()
	await _deliver(game, 0, count)
	await _until(func() -> bool: return game.phase == Dispatch.Phase.FINISHED, 20.0)
	var receipt := game.career.pending_invoice()
	var plain: int = offer.callout + count * offer.rate + receipt.bonus - quote.running - quote.transport
	_expect(receipt.get("condition_pay") == offer.condition_pay and receipt.net == plain + offer.condition_pay,
		"Settlement adds the premium once: %s vs %d + %d" % [str(receipt.get("net")), plain, offer.condition_pay])
	_expect(game.hud._clock.text.contains("Night premium  " + Economy.money(offer.condition_pay)),
		"The invoice shows the night premium line")
	_close(game)


## Night at every site stays inside the light budget.
func _lights() -> void:
	for site: String in SITES:
		var found := _find(site, JobBoard.NIGHT)
		if found.is_empty():
			_expect(false, "No offer found at " + site)
			continue
		var game := await _open(found, "d")
		game.start_or_restart()
		await _steps(3)
		var count := _count_lights(game)
		var culled: Array = game._active_layout().get_meta(NightLighting.CULLED, [])
		print("night lights at %s: %d on, %d site lamps faked" % [site, count, culled.size()])
		_expect(count <= MAX_LIGHTS, "No more than four lights at " + site)
		_expect(game._active_layout().has_node(NodePath(NightLighting.NIGHT_NODE)), "Night lamps at " + site)
		_close(game)


## Holt's truck on a two-crew night shift has its lamps and spot but no light of its own.
func _holt_night() -> void:
	var found := _find("", JobBoard.NIGHT, true)
	if found.is_empty():
		_expect(false, "No two-crew offer found")
		return
	var game := await _open(found, "d")
	game.start_or_restart()
	await _steps(3)
	var lights: Node3D = game.holt.truck.get_node(NodePath(TruckLights.NODE))
	var count := _count_lights(game)
	print("night lights on a two-crew shift at %s: %d" % [JobBoard.site_of(found.board[found.id]), count])
	_expect(lights.visible and not lights.get_node("Headlight").visible and count <= MAX_LIGHTS,
		"Holt's truck is lit without a real light")
	_close(game)


## A day shift after a night one puts back the site lamps, the sun and the sky.
func _day_after_night() -> void:
	var found := _find(JobBoard.CEDAR, JobBoard.NIGHT)
	var game := await _open(found, "d")
	var environment: Environment = game.get_node("WorldEnvironment").environment
	game.start_or_restart()
	await _steps(3)
	_expect(environment.sky == NightLighting.night_sky(), "Night has its own sky")
	game._reset_job(0, false)
	await _steps(3)
	var lights: Node3D = game.truck.get_node(NodePath(TruckLights.NODE))
	_expect(environment.sky != NightLighting.night_sky() and environment.sky != null and game.get_node("Sun").visible and not lights.visible
		and not game.warehouse.has_node(NodePath(NightLighting.NIGHT_NODE))
		and not game.warehouse.has_meta(NightLighting.CULLED), "Practice after a night shift is a day again")
	_close(game)


func _count_lights(game: Node) -> int:
	var count := 0
	for found: Node in game.find_children("*", "Light3D", true, false):
		if (found as Light3D).is_visible_in_tree():
			count += 1
	return count


func _texts(node: Node) -> String:
	var text := ""
	if node is Label or node is Button:
		text += node.text + "\n"
	for child: Node in node.get_children():
		text += _texts(child)
	return text


## A priced board with an offer at the site, set to the condition. Crew finds a two-crew offer anywhere.
func _find(site: String, condition: String, crew := false) -> Dictionary:
	var fleet := range(Truck.PROFILES.size())
	for seed_value: int in range(1, 400):
		var day := 8 + seed_value % 40
		var board := JobBoard.generate(day, seed_value, fleet, true, {}, [])
		for id: String in board:
			var offer: Dictionary = board[id]
			if (JobBoard.site_of(offer) == site or crew) and offer.get("two_crew", false) == crew and JobBoard.event_of(offer).is_empty() \
					and (site != JobBoard.CEDAR or _clean(offer)):
				offer.condition = condition
				for each: Dictionary in board.values():
					Economy.price_offer(each)
				return {"board": board, "id": id, "day": day, "seed": seed_value, "fleet": fleet,
					"truck": _truck_for(offer)}
	return {}


func _clean(offer: Dictionary) -> bool:
	return offer.pickups.size() >= 2 and not offer.has("closure") and not offer.get("dock_check_in", false) \
		and not offer.get("stack", false) and (offer.pickups + offer.drops).all(func(at: Vector3) -> bool: return at.y == 0.0)


func _truck_for(offer: Dictionary) -> int:
	for profile: int in Truck.PROFILES.size():
		if Contracts.equipment_requirement(offer, profile).is_empty():
			return profile
	return Truck.STARTER


func _save(found: Dictionary, suffix: String) -> void:
	var board: Dictionary = found.board
	var seen := {}
	for offer: Dictionary in board.values():
		seen[offer.signature] = true
	var state := {"day": found.day, "cash": 500000, "accepted": "", "receipts": [], "invoice_pending": false,
		"economy_version": Economy.VERSION, "save_version": Career.SAVE_VERSION, "clients": {}, "messages": [],
		"board_version": Career.BOARD_VERSION, "board_seed": found.seed, "seen_jobs": seen, "recent_jobs": [],
		"board": board.duplicate(true), "offers": board.keys(), "invoice_shift": {},
		"fleet": found.fleet, "truck": found.truck}
	var save := ConfigFile.new()
	save.set_value("career", "state", state)
	save.save(_path + suffix)


func _open(found: Dictionary, suffix: String) -> Dispatch:
	_save(found, suffix)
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
	return game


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
