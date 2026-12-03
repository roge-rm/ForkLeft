extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Career := preload("res://scripts/career.gd")
const JobBoard := preload("res://scripts/job_board.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Truck := preload("res://scripts/truck.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Economy := preload("res://scripts/career_economy.gd")
const HUD := preload("res://scripts/job_hud.gd")
const Clients := preload("res://scripts/clients.gd")
const Holt := preload("res://scripts/holt.gd")

var _failures := 0
var _path := "user://generated-career-%d.cfg" % Time.get_ticks_usec()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_boards()
	_check_legacy()
	_check_easy_days()
	_check_standing()
	_check_priority_boards()
	_check_holt_boards()
	_check_holt_takes()
	await _play()
	await _old_terms()
	await _ordered_dock()
	for path: String in [_path, _path + ".legacy", _path + ".options", _path + ".record", _path + ".easy", _path + ".standing",
			_path + ".holt"]:
		DirAccess.remove_absolute(path)
	if _failures == 0:
		print("Generated career passed: diverse saved boards, old bookings, Dispatch, shift restart and invoice.")
	quit(mini(1, _failures))


func _check_boards() -> void:
	var seen := {}
	var recent := []
	var venues := {}
	var all_families := {}
	var fleet := [Truck.STARTER]
	var few_offers := 0
	for day: int in range(1, 181):
		if day == 61:
			fleet = [Truck.STARTER, Truck.COMPACT, Truck.COUNTERBALANCE, Truck.REACH, Truck.PNEUMATIC,
				Truck.ROUGH_NIMBLE, Truck.ROUGH_HEAVY, Truck.STAND_UP, Truck.INDUSTRIAL, Truck.HANDLER]
		var board := JobBoard.generate(day, 62123, fleet, day > 3, seen, recent)
		var playable := 0
		for offer: Dictionary in board.values():
			playable += int(Contracts.equipment_requirement(offer, Truck.STARTER).is_empty())
			venues[JobBoard.site_of(offer)] = true
			all_families[offer.family] = true
			_expect(offer.id == "shift_" + JobBoard.signature(offer), "Offer has a canonical stable ID")
		few_offers += int(board.size() < 4)
		_expect(playable >= 3, "Day %d has at least three Mini jobs" % day)
	_expect(venues.size() == 12 and all_families.size() >= 34, "All twelve sites and equipment roles have work")
	_expect(seen.size() >= 850 and few_offers == 0, "180 generated boards are supplied with unique work")
	var starters_only := {}
	var starter_recent := []
	for day: int in range(1, 181):
		var board := JobBoard.generate(day, 73645, [Truck.STARTER], false, starters_only, starter_recent)
		var playable := 0
		for offer: Dictionary in board.values():
			playable += int(Contracts.equipment_requirement(offer, Truck.STARTER).is_empty())
		_expect(playable >= 3, "A career that keeps its Mini can still book Day %d" % day)

	var job := Contracts.YARD.duplicate(true)
	var original := JobBoard.signature(job)
	job.name = "Another label"
	job.rate *= 2
	job.mass += 2.0
	job.numbers = ["A", "B", "C"]
	for index: int in job.pickups.size():
		job.pickups[index].x = 60.0 - job.pickups[index].x
		job.drops[index].x = 60.0 - job.drops[index].x
	job.pickups.reverse()
	job.drops.reverse()
	_expect(JobBoard.signature(job) == original, "Mirror, relabelling and unordered iteration give the same signature")
	job.drops.reverse()
	_expect(JobBoard.signature(job) != original, "Reassigning bays across the yard changes the route")
	_expect(JobBoard.generate(1, 12, [Truck.STARTER], false, {}, []) 		== JobBoard.generate(1, 12, [Truck.STARTER], false, {}, []), "Seeded generation is reproducible")


func _check_legacy() -> void:
	var path := _path + ".legacy"
	var save := ConfigFile.new()
	save.set_value("career", "state", {"day": 3, "cash": 450, "offers": [Contracts.RECEIVING.id],
		"accepted": Contracts.RECEIVING.id, "receipts": [], "invoice_pending": false})
	_expect(save.save(path) == OK, "Write a pre-generation booking")
	var career := Career.new(path)
	_expect(career.error == OK and career.accepted() == Contracts.RECEIVING.id and career.cash() == 450
		and career.contract_for(career.accepted()) == Contracts.RECEIVING, "Legacy booking keeps its original work and terms")
	var invoice := {"reason": "Clocked out", "delivered": 1, "total": 5, "labour": 80, "bonus": 0,
		"charges": 0, "net": 80, "losses": []}
	_expect(career.settle(Contracts.RECEIVING.id, 3, invoice) == OK, "Settle the old booking")
	career = Career.new(path)
	_expect(career.error == OK and career.cash() == 530 and career.pending_invoice().net == 80
		and career.offers().front().begins_with("shift_"), "Original invoice reopens alongside the next generated board")
	save.set_value("career", "state", {"day": 4, "cash": 530, "offers": [Contracts.RETURNS.id],
		"accepted": "", "receipts": [career.pending_invoice()], "invoice_pending": true})
	_expect(save.save(path) == OK, "Write a pre-generation pending invoice")
	career = Career.new(path)
	_expect(career.error == OK and career.pending_invoice().contract == Contracts.RECEIVING.id
		and career.contract_for(Contracts.RECEIVING.id) == Contracts.RECEIVING, "Legacy pending invoice keeps the original contract")
	var valid_save := ConfigFile.new()
	valid_save.load(path)
	var state: Dictionary = valid_save.get_value("career", "state")
	state.board = 0
	valid_save.set_value("career", "state", state)
	valid_save.save(path)
	_expect(Career.new(path).error == ERR_INVALID_DATA, "Invalid board data is rejected")

	state.board = {}
	state.offers = []
	state.invoice_pending = false
	valid_save.set_value("career", "state", state)
	valid_save.save(path)
	career = Career.new(path)
	_expect(career.can_pass_day() and career.pass_day() == OK and career.day() == 5
		and career.cash() == 2120 and not career.offers().is_empty(),
		"An empty board can advance without an invoice or cash change")


## New offers on Days 1 to 3 get 20% more deadline. Saved boards keep theirs and targets stay inside.
func _check_easy_days() -> void:
	var families := ["morning_receiving", "floor_returns", "shelf_top_up", "packing_transfer", "dock_staging",
		"yard_outbound", "gate_collection", "yard_sort"]
	for entry: Array in JobBoard.OPENING_VENUES:
		families.append_array(entry)
	var checked := 0
	for family: String in families:
		var early := RandomNumberGenerator.new()
		var later := RandomNumberGenerator.new()
		early.seed = hash(family)
		later.seed = early.seed
		var easy := JobBoard._candidate(family, 3, early)
		var normal := JobBoard._candidate(family, 4, later)
		if easy.is_empty() or normal.is_empty():
			continue
		checked += 1
		_expect(easy.deadline == roundf(normal.deadline * 1.2 / 30.0) * 30.0 and fmod(easy.deadline, 30.0) == 0.0,
			"Day 3 %s gets 20%% more deadline, got %s against %s" % [family, easy.deadline, normal.deadline])
	_expect(checked >= 10, "Day 1 to 3 deadlines checked across %d families" % checked)
	var path := _path + ".easy"
	var career := Career.new(path)
	var deadlines := {}
	for day: int in range(1, 5):
		for id: String in career.offers():
			var offer := career.contract_for(id)
			_expect(offer.target < offer.deadline and offer.target <= offer.deadline * 0.8,
				"Day %d target %s stays under the deadline %s" % [day, offer.target, offer.deadline])
			if day == 1:
				deadlines[id] = offer.deadline
		if day == 1:
			var save := ConfigFile.new()
			save.load(path)
			var state: Dictionary = save.get_value("career", "state")
			var first: String = state.offers[0]
			state.board[first].deadline += 30.0
			deadlines[first] = state.board[first].deadline
			save.set_value("career", "state", state)
			save.save(path)
			career = Career.new(path)
			for saved: String in career.offers():
				_expect(career.contract_for(saved).deadline == deadlines[saved], "A saved board keeps its deadlines")
		career._state.offers = []
		career._state.board = {}
		_expect(career.pass_day() == OK, "Open day %d" % (day + 1))


func _play() -> void:
	root.size = Vector2i(800, 450)
	var game := await _open()
	var career: Career = game.career
	var offers := career.offers().duplicate()
	var first_id: String = offers[0]
	var first := career.contract_for(first_id).duplicate(true)
	_expect(offers.size() == JobBoard.SIZE and game.shift.contract == first, "Dispatch loads the first generated shift")
	game.hud._job_board.pressed.emit()
	game.hud._contract_buttons[1].pressed.emit()
	await _steps(6)
	_expect(game.yard != null and game.yard.visible and not game.warehouse.visible, "Selecting the yard opens the yard scene and preview")
	game.hud._contract_buttons[0].pressed.emit()
	await _steps(6)
	_expect(game.warehouse.visible and first.name == game.hud._job_title.text
		and game.hud._action.text == "Start shift", "Selecting Cedar restores its preview and booking action")
	game.hud._action.pressed.emit()
	await _steps(12)
	_expect(game.phase == Dispatch.Phase.RUNNING and game.shift.contract == first, "Start shift uses the saved Cedar layout")
	await _lift_first_pallet(game, first.pickups[0])
	game.shift.loads[0].freeze = true
	game.shift.loads[0].position.z += 2.0
	await _close(game)
	game = await _open()
	_expect(game.career.accepted() == first_id and game.career.offers() == offers and game.shift.contract == first
		and game.shift.loads[0].position.distance_to(first.pickups[0]) < 0.01,
		"Reopen restarts the booked shift at its original positions")
	for attempt: int in 2:
		game.start_or_restart()
		await _steps(15)
		var job: Dictionary = game.shift.contract
		for index: int in game.shift.loads.size():
			Delivery.reset_body(game.shift.loads[index], job.drops[index] + Vector3.UP * 0.002, false)
		await _steps(50)
		_expect(game.phase == Dispatch.Phase.FINISHED and game.career.pending_invoice().labour == job.pickups.size() * job.rate,
			"Generated Cedar shift settles through the ordinary invoice")
		var receipt: Dictionary = game.career.pending_invoice()
		_expect(receipt.get("standing_moved") == [2 + attempt, 3 + attempt]
			and game.career.standing(receipt.customer) == 3 + attempt
			and "standing up to %d" % (3 + attempt) in game.hud._clock.text,
			"A three-star shift raises the client's standing and the invoice says so, got %s" % [receipt.get("standing_moved")])
		var notes := game.career.todays_messages()
		_expect(not notes.is_empty() and notes.size() <= 2 and notes[0].kind == ("priority" if attempt == 0 else "thanks")
			and Clients.FOREMEN[receipt.customer] in notes[0].from,
			"The client sends a note after three stars, got %s" % [notes])
		_expect(Economy.graded(job) and receipt.get("stars") == 3 and receipt.bonus == job.grade_bonus[3]
			and "Grade bonus" in game.hud._clock.text, "A fast clean generated shift earns three stars, got %s" % receipt)
		var record := Career.new(_path).best(job)
		_expect(record.get("stars") == 3 and record.get("time", INF) <= receipt.time + 0.001,
			"The best grade and time save for the job family and site, got %s" % record)
		game.hud.show_career(game.career, job, HUD.Status.DISPATCH, "", true)
		_expect(game.hud._job_best.visible and game.hud._job_best_stars.stars == 3
			and game.hud._job_best_text.text == "Best: 3 stars, " + game.hud._short_time(record.get("time", 0.0))
			and "Target %s · 3 stars pay" % game.hud._short_time(job.target) in game.hud._career_note.text,
			"The job card shows the target, three-star bonus and best grade, got %s / %s" % [
				game.hud._job_best_text.text, game.hud._career_note.text])
		await _close(game)
		game = await _open()
		_expect(game.phase == Dispatch.Phase.FINISHED and game.shift.contract == job
			and game.shift.invoice.contract == job.id, "Pending invoice reopens with the completed job")
		_expect(game.career.settle(job.id, game.career.day() - 1, game.shift.invoice) != OK, "Settlement cannot pay twice")
		game.hud._dispatch_exit.pressed.emit()
		await _steps(6)
		_expect(game.phase == Dispatch.Phase.READY and job.id not in game.career.offers(), "Next day shows new offers")
		_expect(game.hud._message_card.visible and game.hud._message_lines.get_child_count() == notes.size(),
			"The Dispatch office shows today's messages")
		game.select_contract(game.career.offers()[0])
		await _steps(3)
		_expect(game.hud._job_standing.level == game.career.standing(game.shift.contract.customer),
			"The job card shows the client's standing")
		game.select_contract(game.career.offers()[0])
		await _steps(6)
		_expect(JobBoard.site_of(game.shift.contract) == JobBoard.CEDAR and game.shift.contract.signature != first.signature,
			"The same site has a different handling job")
	await _close(game)


## Standing rules, quiet spells, the message log and standing contracts for any client.
func _check_standing() -> void:
	_expect(Clients.change({"delivered": 3, "total": 3, "charges": 0, "stars": 3}) == 1
		and Clients.change({"delivered": 3, "total": 3, "charges": 0, "stars": 2}) == 1
		and Clients.change({"delivered": 3, "total": 3, "charges": 0, "stars": 1}) == 0
		and Clients.change({"delivered": 3, "total": 3, "charges": 0}) == 1
		and Clients.change({"delivered": 2, "total": 3, "charges": 90, "stars": 0}) == -1
		and Clients.change({"delivered": 1, "total": 3, "charges": 0, "stars": 0}) == -1,
		"Stars raise standing, write-offs and unfinished shifts lower it")
	var path := _path + ".standing"
	var career := Career.new(path)
	var cedar := Contracts.CEDAR_ROUTE.customer as String
	_expect(career.standing(cedar) == Clients.DEFAULT and career.messages().size() == 1
		and career.messages()[0].kind == "welcome", "A new career starts every client at 2 with a welcome note")
	var outcomes := [[0, 1], [0, 1], [3, 0], [3, 0], [3, 0], [3, 0], [3, 0], [3, 0], [0, 0], [0, 0]]
	var expected := [1, 0, 1, 2, 3, 4, 5, 5, 4, 3]
	for index: int in outcomes.size():
		var id := ""
		for attempt: int in 12:
			for offer_id: String in career.offers():
				if career.contract_for(offer_id).customer == cedar and not career.quote(offer_id).is_empty():
					id = offer_id
					break
			if not id.is_empty():
				break
			career._state.offers = []
			career._state.board = {}
			career.pass_day()
		_expect(not id.is_empty(), "A quiet Cedar still offers work")
		var offer := career.contract_for(id)
		var count: int = offer.pickups.size()
		var stars: int = outcomes[index][0]
		var lost: int = outcomes[index][1]
		var delivered := count - lost if index < 8 else count - 1
		_expect(career.accept(id, true) == OK, "Book a Cedar shift")
		var day := career.day()
		_expect(career.settle(id, day, {"reason": "Clocked out", "delivered": delivered, "total": count,
			"labour": 0, "bonus": 0, "charges": lost * offer.loss, "net": 0, "losses": [], "stars": stars,
			"time": 200.0}) == OK, "Settle a Cedar shift")
		var receipt := career.pending_invoice()
		_expect(career.standing(cedar) == expected[index] and receipt.standing_moved[1] == expected[index]
			and receipt.get("standing_earned", false) == (index == 6),
			"Shift %d leaves Cedar at %d, got %d" % [index, expected[index], career.standing(cedar)])
		if index == 0:
			_expect(career.quiet(cedar) and career._state.clients[cedar].quiet_until == career.day() + Clients.QUIET_DAYS
				and career.todays_messages()[0].kind == "quiet", "A drop to 1 makes Cedar quiet for a few days")
		if index == 6:
			_expect(career.todays_messages()[0].kind == "regular" and career.offers().any(func(next: String) -> bool:
				return career.contract_for(next).get("standing", false)), "Standing 5 brings Cedar's regular route")
		_expect(career.acknowledge_invoice() == OK, "Close the invoice")
	for day: int in 30:
		career._state.offers = []
		career._state.board = {}
		career.pass_day()
	_expect(career.messages().size() == Clients.MESSAGE_LIMIT and Career.new(path).messages() == career.messages(),
		"The career keeps the last 20 messages")
	var kinds := {}
	for message: Dictionary in career.messages():
		kinds[message.kind] = true
		_expect(not "{" in message.text and not "—" in message.text, "Message is filled: " + message.text)
	_expect(kinds.has("heads_up") or kinds.has("new_client") or kinds.has("truck"), "Quiet days still bring news")


## Priority work, quiet clients and standing contracts for clients other than Cedar.
func _check_priority_boards() -> void:
	var pine := "Pine Market Produce"
	var cedar := Contracts.CEDAR_ROUTE.customer as String
	var default_clients := {cedar: {"standing": 2, "quiet_until": 0}, pine: {"standing": 2, "quiet_until": 0}}
	var priority := 0
	var wrong_priority := 0
	var regular_days := 0
	var quiet_cedar := 0
	var normal_cedar := 0
	for day: int in range(2, 60):
		_expect(JobBoard.generate(day, 911, [Truck.STARTER], false, {}, [])
			== JobBoard.generate(day, 911, [Truck.STARTER], false, {}, [], Truck.STARTER, default_clients),
			"Clients at the default standing leave the board unchanged")
		var raised := {cedar: {"standing": 3, "quiet_until": 0}, pine: {"standing": 5, "quiet_until": 0}}
		var board := JobBoard.generate(day, 911, [Truck.STARTER], false, {}, [], Truck.STARTER, raised)
		var first: Dictionary = board.values()[0]
		regular_days += int(first.get("regular", false) and first.customer == pine and first.priority)
		for offer: Dictionary in board.values():
			if offer.get("priority", false):
				priority += 1
				wrong_priority += int(offer.customer not in [cedar, pine])
				var plain := offer.duplicate(true)
				plain.erase("priority")
				Economy.price_offer(plain)
				Economy.price_offer(offer)
				var gross: int = offer.callout + offer.rate * offer.pickups.size()
				var base: int = plain.callout + plain.rate * plain.pickups.size()
				_expect(gross > base and gross <= roundi(base * Economy.PRIORITY_PAY) + 10,
					"Priority %s pays more, %d against %d" % [offer.family, gross, base])
		var quiet := {cedar: {"standing": 1, "quiet_until": 100}}
		for offer: Dictionary in JobBoard.generate(day, 911, [Truck.STARTER], false, {}, [], Truck.STARTER, quiet).values():
			quiet_cedar += int(offer.customer == cedar)
		for offer: Dictionary in JobBoard.generate(day, 911, [Truck.STARTER], false, {}, []).values():
			normal_cedar += int(offer.customer == cedar)
	print("Standing boards: %d priority offers, %d regular days, Cedar quiet %d against %d" % [
		priority, regular_days, quiet_cedar, normal_cedar])
	_expect(priority >= 20 and wrong_priority == 0, "Clients at standing 3 or more get priority work, got %d" % priority)
	_expect(regular_days >= 50, "A client at 5 gets a standing contract slot, got %d days" % regular_days)
	_expect(quiet_cedar > 0 and quiet_cedar < normal_cedar * 0.85,
		"A quiet client offers less often but still offers, %d against %d" % [quiet_cedar, normal_cedar])


func _check_holt_boards() -> void:
	var quoting_boards := 0
	var crews := {}
	var seen := {}
	var recent := []
	for day: int in range(1, 121):
		var board := JobBoard.generate(day, 911, [Truck.STARTER], false, seen, recent)
		var quotes := board.values().filter(func(offer: Dictionary) -> bool: return offer.get("holt_quote", false))
		_expect(quotes.size() <= 1 and (day >= Holt.QUOTE_DAY or quotes.is_empty()), "At most one Holt quote on day %d" % day)
		quoting_boards += int(not quotes.is_empty())
		for offer: Dictionary in quotes:
			_expect(not offer.get("regular", false) and not offer.get("standing", false), "Holt never quotes regular work")
		for offer: Dictionary in board.values():
			if not offer.get("two_crew", false):
				continue
			var site := JobBoard.site_of(offer)
			crews[site] = crews.get(site, 0) + 1
			_expect(day >= Holt.CREW_DAY and Holt.CREW_SITES.has(site) and offer.pickups.size() == Holt.CREW_LOADS
				and not offer.get("holt_quote", false) and not offer.has("closure"), "Two-crew offer on day %d fits Holt's rules" % day)
			_expect(offer.id == "shift_" + JobBoard.signature(offer), "Two-crew offer has its own stable ID")
			for at: Vector3 in offer.pickups + offer.drops:
				for load: Dictionary in Holt.CREW_SITES[site].plan:
					for holt_at: Vector3 in [load.pickup, load.bay]:
						_expect(absf(at.x - holt_at.x) > 1.6 or absf(at.z - holt_at.z) > 1.4,
							"Two-crew loads stay clear of Holt's lanes")
	print("Holt boards: %d of 120 with a quote, two-crew offers %s" % [quoting_boards, crews])
	_expect(quoting_boards >= 25 and quoting_boards <= 60, "Holt quotes on some boards, got %d" % quoting_boards)
	_expect(crews.get("juniper", 0) >= 3 and crews.get("cedar", 0) >= 3, "Both two-crew sites get work")


# Holt takes a quoted job the board closes on, without touching standing, and its client says so.
func _check_holt_takes() -> void:
	var path := _path + ".holt"
	var career := Career.new(path)
	var save := ConfigFile.new()
	save.load(path)
	var state: Dictionary = save.get_value("career", "state")
	var quoted_id: String = state.offers[1]
	var taken_id: String = state.offers[0]
	state.board[quoted_id].holt_quote = true
	state.board[taken_id].holt_quote = true
	var quoted_customer: String = state.board[quoted_id].customer
	save.set_value("career", "state", state)
	save.save(path)
	career = Career.new(path)
	_expect(career.error == OK and career.contract_for(quoted_id).holt_quote, "A quoted offer saves with the board")
	var before := career.standing(quoted_customer)
	var offer := career.contract_for(taken_id)
	var count: int = offer.pickups.size()
	_expect(career.accept(taken_id, true) == OK, "Book the other quoted job")
	_expect(career.settle(taken_id, career.day(), {"reason": "Order complete", "delivered": count, "total": count,
		"labour": 0, "bonus": 0, "charges": 0, "net": 0, "losses": [], "stars": 2, "time": 200.0}) == OK, "Settle it")
	var record := career.holt_record()
	_expect(record.quotes_won == 1 and record.quotes_lost == 1, "Holt's record counts the job you took and the one it took")
	var notes := career.todays_messages().filter(func(message: Dictionary) -> bool: return message.kind == "holt")
	_expect(notes.size() == 1 and notes[0].from.ends_with(quoted_customer) and notes[0].text.contains("Holt Lifting"),
		"%s mentions Holt in its next message" % quoted_customer)
	if quoted_customer != offer.customer:
		_expect(career.standing(quoted_customer) == before, "Losing a quote to Holt leaves standing alone")
	career = Career.new(path)
	_expect(career.error == OK and career.holt_record().quotes_lost == 1, "Holt's record reopens with the save")
	print("Holt message: ", notes[0].text if not notes.is_empty() else "")


# A 0.15.0 board priced with the per-minute bonus keeps it through booking, reopening and the invoice.
func _old_terms() -> void:
	var path := _path + ".terms"
	var career := Career.new(path)
	var save := ConfigFile.new()
	save.load(path)
	var state: Dictionary = save.get_value("career", "state")
	for offer: Dictionary in state.board.values():
		var gross: int = offer.callout + offer.rate * offer.pickups.size()
		for field: String in ["terms", "target", "grade_bonus"]:
			offer.erase(field)
		offer.bonus_rate = maxi(5, roundi(gross / 100.0))
		offer.bonus_cap = offer.bonus_rate * 4
	save.set_value("career", "state", state)
	_expect(save.save(path) == OK, "Write a board with the old bonus terms")
	career = Career.new(path)
	var id: String = career.offers()[0]
	var old: Dictionary = career.contract_for(id).duplicate(true)
	_expect(career.error == OK and not Economy.graded(old) and career.best(old).is_empty(),
		"A save without grades or records opens unchanged")
	_expect(career.accept(id, true) == OK, "Book an old-terms shift")
	var game := Main.instantiate() as Dispatch
	game.career_path = path
	game.options_path = path + ".options"
	game.best_path = path + ".record"
	root.add_child(game)
	await _steps(6)
	_expect(game.career.accepted() == id and game.shift.contract == old, "The booked old-terms shift reopens unchanged")
	game.hud.show_career(game.career, old, HUD.Status.DISPATCH, "", true)
	_expect("Clean bonus up to" in game.hud._career_note.text and not game.hud._job_best.visible,
		"The old-terms card keeps its clean bonus line")
	game.start_or_restart()
	await _steps(15)
	game.elapsed = old.deadline - 150.0
	for index: int in game.shift.loads.size():
		Delivery.reset_body(game.shift.loads[index], old.drops[index] + Vector3.UP * 0.002, false)
	await _steps(50)
	var receipt := game.career.pending_invoice()
	var bonus := mini(2 * int(old.bonus_rate), int(old.bonus_cap))
	_expect(game.phase == Dispatch.Phase.FINISHED and receipt.get("bonus") == bonus and not receipt.has("stars")
		and "Time bonus" in game.hud._clock.text and not game.hud._invoice_stars.visible,
		"The old-terms shift pays its per-minute bonus, got %s" % receipt)
	await _close(game)
	game = Main.instantiate() as Dispatch
	game.career_path = path
	game.options_path = path + ".options"
	game.best_path = path + ".record"
	root.add_child(game)
	await _steps(6)
	_expect(game.phase == Dispatch.Phase.FINISHED and game.shift.invoice.get("bonus") == bonus
		and "Time bonus" in game.hud._clock.text and game.career.best(old).is_empty(),
		"The pending old-terms invoice reopens with its bonus")
	game.hud._dispatch_exit.pressed.emit()
	await _steps(6)
	_expect(game.career.offers().all(func(next: String) -> bool: return Economy.graded(game.career.contract_for(next))),
		"The next board uses the grade terms")
	await _close(game)
	for suffix: String in ["", ".options", ".record"]:
		DirAccess.remove_absolute(path + suffix)


func _ordered_dock() -> void:
	var save := ConfigFile.new()
	save.set_value("career", "state", {"day": Contracts.STAND_UP_DAY, "cash": 5000,
		"offers": [Contracts.RETURNS.id], "accepted": "", "receipts": [], "invoice_pending": false})
	_expect(save.save(_path) == OK, "Prepare an older career at the dock unlock")
	var game := await _open()
	var dock := {}
	for id: String in game.career.offers():
		var offer: Dictionary = game.career.contract_for(id)
		if offer.get("family") == Contracts.TRAILER_LOADING.id:
			dock = offer
			break
	_expect(not dock.is_empty() and dock.get("ordered", false), "Day 14 has a generated nose-first loading job")
	if not dock.is_empty():
		game.select_contract(dock.id)
		await _steps(5)
		game.start_or_restart()
		await _steps(12)
		_expect("Load 1" in game.shift.objective(game.truck, game.elapsed), "The dock objective starts with Load 1")
		Delivery.reset_body(game.shift.loads[1], dock.drops[1] + Vector3.UP * 0.002, false)
		await _steps(30)
		_expect(game.shift.next_stamp() == -1, "A later trailer bay cannot be stamped first")
		Delivery.reset_body(game.shift.loads[0], dock.drops[0] + Vector3.UP * 0.002, false)
		await _steps(30)
		_expect(game.shift.next_stamp() == 0, "The nose bay is ready to stamp")
		game.shift.stamp(0)
		await _steps(30)
		_expect(game.shift.next_stamp() == 1, "The next bay opens after the nose is stamped")
	await _close(game)


func _lift_first_pallet(game: Dispatch, pickup: Vector3) -> void:
	var load := game.shift.loads[0]
	Delivery.reset_body(game.truck, pickup + Vector3(0, Truck.PROFILES[Truck.STARTER].get("ride_height", 0.407), 2.25), false)
	for index: int in 280:
		if game.truck.position.z - pickup.z < 1.31:
			break
		game.controls.drive = 0.28
		await physics_frame
	game.controls.drive = 0.0
	game.controls.brake = true
	await _steps(35)
	game.controls.lift = 1.0
	await _steps(43)
	game.controls.lift = 0.0
	_expect(load.tine_truck == game.truck and load.position.y > 0.10 and not load.cargo_damaged,
		"The starter physically lifts a generated inbound pallet from its approach")


func _open() -> Dispatch:
	var game := Main.instantiate() as Dispatch
	game.career_path = _path
	game.options_path = _path + ".options"
	game.best_path = _path + ".record"
	root.add_child(game)
	await _steps(6)
	return game


func _close(game: Dispatch) -> void:
	root.remove_child(game)
	game.queue_free()
	await process_frame


func _steps(count: int) -> void:
	for index: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
