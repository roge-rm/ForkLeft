extends RefCounted

const Contracts := preload("res://scripts/contracts.gd")
const JobBoard := preload("res://scripts/job_board.gd")
const Venues := preload("res://scripts/venue_catalogue.gd")
const BOARD_VERSION := JobBoard.VERSION
const Truck := preload("res://scripts/truck.gd")
const Economy := preload("res://scripts/career_economy.gd")
const SAVE_PATH := "user://career.cfg"
const SLOT_COUNT := 3
const NAME_LIMIT := 24
const COMPACT_PRICE: int = Economy.STOCK[Truck.COMPACT][0]
const COUNTERBALANCE_PRICE: int = Economy.STOCK[Truck.COUNTERBALANCE][0]
const REACH_PRICE: int = Economy.STOCK[Truck.REACH][0]
const PNEUMATIC_PRICE: int = Economy.STOCK[Truck.PNEUMATIC][0]
const TIMBER_NIMBLE_PRICE: int = Economy.STOCK[Truck.ROUGH_NIMBLE][0]
const TIMBER_HEAVY_PRICE: int = Economy.STOCK[Truck.ROUGH_HEAVY][0]
const STAND_UP_PRICE: int = Economy.STOCK[Truck.STAND_UP][0]
const MINI_TRADE := Economy.MINI_TRADE
# Clean Cedar shifts that earned the standing contract before client standing. Old saves convert from it.
const CEDAR_CLEAN_SHIFTS := 3
# Version 2 adds client standing and messages.
const SAVE_VERSION := 2
const Clients := preload("res://scripts/clients.gd")
const Holt := preload("res://scripts/holt.gd")
const ORIENTATION_PENDING := "pending"
const ORIENTATION_DONE := "done"
const Hints := preload("res://scripts/shift_hints.gd")
const TruckPaint := preload("res://art/kit/truck_paint.gd")

var error: Error = OK
var _path: String
var _state: Dictionary
var _met_mechanics := {}


func _init(path: String, name := "", operator := {}) -> void:
	_path = path
	var save := ConfigFile.new()
	error = save.load(_path)
	if error == OK:
		var state: Variant = save.get_value("career", "state", {})
		if not state is Dictionary or not _valid(state):
			error = ERR_INVALID_DATA
		else:
			_state = state
			if not state.has("board_version"):
				error = _migrate_board(state)
			if error == OK and not _state.has("economy_version") and can_change_truck():
				var next := _state.duplicate(true)
				_migrate_wallet(next)
				error = _commit(next)
			if error == OK and _state.get("save_version", 1) < SAVE_VERSION:
				var next := _state.duplicate(true)
				_migrate_clients(next)
				error = _commit(next)
	elif error == ERR_FILE_NOT_FOUND:
		var state := {"day": 1, "cash": 0, "accepted": "", "receipts": [], "invoice_pending": false,
			"economy_version": Economy.VERSION, "save_version": SAVE_VERSION, "clients": {}, "messages": []}
		if not name.is_empty():
			state.name = name
			state.operator = operator.duplicate(true)
			# Only careers made from the menu offer Orientation. Older saves have no field.
			state.orientation = ORIENTATION_PENDING
		_setup_board(state)
		_new_board(state)
		_post_messages(state, {}, {}, [], [])
		error = _commit(state)


static func slot_path(base: String, slot: int) -> String:
	return base if slot == 0 else "%s.slot%d" % [base, slot + 1]


static func slot_summary(path: String) -> Dictionary:
	var save := ConfigFile.new()
	if save.load(path) != OK:
		return {}
	var state: Variant = save.get_value("career", "state", {})
	if state is Dictionary and state.get("day") is int:
		return {"name": display_name(state.get("name")), "day": state.day}
	return {}


static func display_name(value: Variant) -> String:
	if value is String and not value.strip_edges().is_empty():
		return value.strip_edges().left(NAME_LIMIT)
	return "Career"


func career_name() -> String:
	return display_name(_state.get("name"))


func operator_profile(fallback: Dictionary) -> Dictionary:
	var profile: Variant = _state.get("operator")
	return profile.duplicate() if profile is Dictionary else fallback.duplicate()


func save_identity(new_name: String, profile: Dictionary) -> Error:
	var clean_name := new_name.strip_edges()
	if error != OK or clean_name.is_empty() or clean_name.length() > NAME_LIMIT:
		return ERR_INVALID_PARAMETER
	var next := _state.duplicate(true)
	next.name = clean_name
	next.operator = profile.duplicate()
	return _commit(next)


func _setup_board(state: Dictionary) -> void:
	state.board_version = BOARD_VERSION
	state.board_seed = randi()
	state.seen_jobs = {}
	state.recent_jobs = []
	state.board = {}
	state.invoice_shift = {}


func _migrate_board(state: Dictionary) -> Error:
	var next := state.duplicate(true)
	_setup_board(next)
	for id: String in state.offers:
		next.seen_jobs[JobBoard.signature(Contracts.BOOK[id])] = true
	for receipt: Dictionary in state.receipts:
		next.seen_jobs[JobBoard.signature(Contracts.BOOK[receipt.contract])] = true
	if next.accepted.is_empty() and not next.invoice_pending:
		_new_board(next)
	return _commit(next)


## Makes the day's board and returns the customers seen on a board for the first time.
func _new_board(state: Dictionary) -> Array:
	if state.get("save_version", 1) < SAVE_VERSION:
		_migrate_clients(state)
	var clients: Dictionary = state.clients
	state.board = JobBoard.generate(state.day, state.board_seed, state.get("fleet", [Truck.STARTER]),
		Clients.standing(clients, Contracts.CEDAR_ROUTE.customer) >= Clients.REGULAR, state.seen_jobs,
		state.recent_jobs, state.get("truck", Truck.STARTER), clients)
	state.offers = state.board.keys()
	if state.has("economy_version"):
		_price_board(state)
	if state.offers.size() < 4:
		push_warning("Only %d fresh job offers on career day %d." % [state.offers.size(), state.day])
	var met := []
	for offer: Dictionary in state.board.values():
		if Clients.meet(clients, offer.customer):
			met.append(offer.customer)
	return met


## Client standing from the receipts so far. Cedar keeps at least the standing its old
## clean-shift count gives, so three clean Cedar shifts still mean the standing contract.
func _migrate_clients(state: Dictionary) -> void:
	var clients := {}
	for receipt: Dictionary in state.receipts:
		Clients.apply(clients, receipt.customer, Clients.change(receipt), int(receipt.day) + 1)
	var cedar := Contracts.CEDAR_ROUTE.customer as String
	var progress := _cedar_progress(state.receipts)
	var floor_level := Clients.REGULAR if progress == CEDAR_CLEAN_SHIFTS else Clients.DEFAULT + progress
	Clients.meet(clients, cedar)
	clients[cedar].standing = maxi(clients[cedar].standing, floor_level)
	for offer: Dictionary in state.get("board", {}).values():
		Clients.meet(clients, offer.customer)
	state.clients = clients
	state.messages = state.get("messages", [])
	state.save_version = SAVE_VERSION


func _post_messages(state: Dictionary, receipt: Dictionary, contract: Dictionary, moved: Array, met: Array,
		taken := []) -> void:
	var trucks := []
	for profile: int in Economy.STOCK:
		if Economy.dealer_day(profile) == state.day and state.day > 1 and not profile in state.get("fleet", []):
			trucks.append(Truck.PROFILES[profile].name)
	var board: Array = state.offers.map(func(id: String) -> Dictionary: return _contract_for(state, id))
	state.messages = Clients.post(state.get("messages", []), Clients.compose(state.day, state.get("board_seed", 0),
		receipt, contract, moved, board, met if state.day > 1 else [], trucks, taken))


## Quoted offers on the board that is closing, other than the one you took. Holt gets them.
func _holt_takes(state: Dictionary, taken_id: String) -> Array:
	var record := Holt.record(state.get("holt", {}))
	var taken := []
	for id: String in state.offers:
		var offer := _contract_for(state, id)
		if not offer.get("holt_quote", false):
			continue
		if id == taken_id:
			record.quotes_won += 1
		else:
			record.quotes_lost += 1
			taken.append(offer)
	state.holt = record
	return taken


func _price_board(state: Dictionary) -> void:
	for offer: Dictionary in state.board.values():
		Economy.price_offer(offer)


func _migrate_wallet(state: Dictionary) -> void:
	var adjustment: int = state.cash * (Economy.LEGACY_WALLET_MULTIPLIER - 1)
	state.cash += adjustment
	state.wallet_adjustment = adjustment
	state.economy_version = Economy.VERSION
	_price_board(state)


func wallet_adjustment() -> int:
	return _state.get("wallet_adjustment", 0)


func _contract_for(state: Dictionary, id: String) -> Dictionary:
	var booked: Dictionary = state.get("board", {}).get(id, {})
	if booked.is_empty():
		var invoice_shift: Dictionary = state.get("invoice_shift", {})
		if invoice_shift.get("id", "") == id:
			return invoice_shift
		return Contracts.BOOK.get(id, {})
	return booked


func contract_for(id: String) -> Dictionary:
	return _contract_for(_state, id)


func _valid_board(state: Dictionary) -> bool:
	if not state.has("board_version"):
		return state.get("board", {}).is_empty() and state.offers.all(func(id: String) -> bool: return Contracts.BOOK.has(id)) \
			and state.receipts.all(func(receipt: Dictionary) -> bool: return Contracts.BOOK.has(receipt.contract))
	if state.board_version != BOARD_VERSION or not state.get("board_seed") is int \
			or not state.get("board") is Dictionary or not state.get("seen_jobs") is Dictionary \
			or not state.get("recent_jobs") is Array or not state.get("invoice_shift") is Dictionary:
		return false
	if state.recent_jobs.size() > JobBoard.RECENT or not state.recent_jobs.all(
			func(traits: Variant) -> bool: return traits is Array and traits.size() == 5):
		return false
	for id: Variant in state.board:
		if not id is String or id not in state.offers or not _valid_generated(state.board[id], id) \
				or not state.seen_jobs.has(state.board[id].signature):
			return false
	if not state.invoice_shift.is_empty():
		if not state.invoice_pending:
			return false
		if not _valid_generated(state.invoice_shift, state.invoice_shift.get("id", "")):
			return false
		if state.receipts.is_empty() or state.receipts.back().contract != state.invoice_shift.id:
			return false
	return true


func _valid_generated(value: Variant, id: String) -> bool:
	if not value is Dictionary or not value.get("signature") is String or id != "shift_" + value.signature \
			or value.get("id") != id:
		return false
	for field: String in ["name", "customer", "brief", "site", "freight", "family"]:
		if not value.get(field) is String:
			return false
	if value.has("venue") and (not value.venue is String or not Venues.SITES.has(value.venue)):
		return false
	if value.has("callout") and (not value.callout is int or value.callout < 0
			or not value.get("transport") is int or value.transport < 0):
		return false
	for field: String in ["rate", "loss", "bonus_rate", "bonus_cap"]:
		if not value.get(field) is int or value[field] < 0:
			return false
	for field: String in ["mass", "deadline"]:
		if not value.get(field) is float or not is_finite(value[field]) or value[field] <= 0.0:
			return false
	if value.has("crew_bonus") and (not value.crew_bonus is int or value.crew_bonus < 0):
		return false
	for flag: String in ["priority", "regular", "standing", "holt_quote", "two_crew"]:
		if not value.get(flag, false) is bool:
			return false
	if value.has("event") and not _valid_event(value):
		return false
	if value.has("condition") and not (value.condition is String and value.condition in JobBoard.CONDITIONS):
		return false
	if value.has("condition_pay") and (not value.condition_pay is int or value.condition_pay < 0):
		return false
	if value.has("terms"):
		var bonus: Variant = value.get("grade_bonus")
		if value.terms != Economy.GRADE_TERMS or not value.get("target") is float \
				or not (value.target > 0.0 and value.target < value.deadline) \
				or not bonus is Array or bonus.size() != Economy.GRADE_SHARE.size() \
				or not bonus.all(func(amount: Variant) -> bool: return amount is int and amount >= 0):
			return false
	if not value.get("pickups") is Array or not value.get("drops") is Array or not value.get("numbers") is Array:
		return false
	var count: int = value.pickups.size()
	return count > 0 and count <= 5 and value.drops.size() == count and value.numbers.size() == count \
		and (value.pickups + value.drops).all(func(at: Variant) -> bool: return at is Vector3 and at.is_finite()) \
		and value.numbers.all(func(number: Variant) -> bool: return number is String)


func _valid_event(offer: Dictionary) -> bool:
	var event: Variant = offer.event
	if not event is Dictionary or not event.get("id") is String:
		return false
	var count: int = offer.get("pickups", []).size()
	match event.id:
		"rush":
			return event.get("pickup") is Vector3 and event.pickup.is_finite() and event.get("drop") is Vector3 \
				and event.drop.is_finite() and event.get("number") is String and count < 5
		"fragile":
			return event.get("load") is int and event.load >= 0 and event.load < count
		"blocked":
			return event.get("aisle") is String and event.get("kind") in ["truck", "spill"] \
				and event.get("at") is Vector3 and event.at.is_finite() and event.get("size") is Vector2 \
				and event.size.is_finite() and event.size.x > 0.0 and event.size.y > 0.0
		"misplaced":
			return event.get("load") is int and event.load >= 0 and event.load < count \
				and event.get("at") is Vector3 and event.at.is_finite() and event.get("area") is String
		"safety":
			var route: Variant = event.get("route")
			return route is Array and route.size() >= 2 \
				and route.all(func(at: Variant) -> bool: return at is Vector3 and at.is_finite()) \
				and event.get("start") is float and event.start >= 0.0 \
				and event.get("length") is float and event.length > 0.0
	return false


func _valid(state: Dictionary) -> bool:
	return state.get("day") is int and state.day >= 1 and state.get("cash") is int \
		and state.get("board", {}) is Dictionary and state.get("offers") is Array and state.offers.size() in range(JobBoard.SIZE + 1) \
		and state.offers.all(func(id: Variant) -> bool:
			return id is String and (Contracts.BOOK.has(id) or state.get("board", {}).has(id))) \
		and (state.get("accepted") == "" or state.get("accepted") in state.offers) \
		and state.get("receipts") is Array and state.receipts.all(_valid_receipt) \
		and state.get("invoice_pending") is bool \
		and (not state.invoice_pending or not state.receipts.is_empty()) \
		and _valid_company(state) and _valid_board(state) and _valid_fleet(state) and _valid_garage(state) and _valid_economy(state) \
		and _valid_bests(state) \
		and state.get("orientation", ORIENTATION_DONE) in [ORIENTATION_PENDING, ORIENTATION_DONE] \
		and state.get("hints_seen", {}) is Dictionary \
		and state.get("save_version", 1) in [1, SAVE_VERSION] \
		and Clients.valid(state.get("clients", {}), state.get("messages", [])) \
		and Holt.valid(state.get("holt", {})) \
		and (not state.invoice_pending or not _contract_for(state, state.receipts.back().contract).is_empty())


func _valid_economy(state: Dictionary) -> bool:
	var booking: Variant = state.get("booking", {})
	if not booking is Dictionary:
		return false
	var version: Variant = state.get("economy_version", 0)
	if not version is int or version not in [0, Economy.VERSION] or not state.get("wallet_adjustment", 0) is int:
		return false
	if state.accepted.is_empty():
		return booking.is_empty()
	var contract := _contract_for(state, state.accepted)
	if not contract.has("callout"):
		return booking.is_empty() and Contracts.equipment_requirement(contract, state.get("truck", Truck.STARTER)).is_empty()
	var profile: Variant = booking.get("truck")
	if version != Economy.VERSION or not profile is int or not Economy.STOCK.has(profile) \
			or not Contracts.equipment_requirement(contract, profile).is_empty():
		return false
	for field: String in ["gross", "running", "transport", "rental", "net"]:
		if not booking.get(field) is int or (field != "net" and booking[field] < 0):
			return false
	var owned: bool = profile in state.get("fleet", [Truck.STARTER])
	return (booking.rental == 0) == owned and booking.transport == contract.transport \
		and booking.gross == contract.callout + contract.rate * contract.pickups.size() \
		and booking.net == booking.gross - booking.rental - booking.running - booking.transport


func _valid_bests(state: Dictionary) -> bool:
	var bests: Variant = state.get("bests", {})
	return bests is Dictionary and bests.keys().all(func(key: Variant) -> bool:
		var best: Variant = bests[key]
		return key is String and best is Dictionary and best.get("stars") is int and best.stars in range(4) \
			and best.get("time", 0.0) is float)


func _valid_fleet(state: Dictionary) -> bool:
	var fleet: Variant = state.get("fleet", [Truck.STARTER])
	var active: Variant = state.get("truck", Truck.STARTER)
	return fleet is Array and fleet.size() in range(1, Truck.PROFILES.size() + 1) \
		and fleet.all(func(profile: Variant) -> bool:
			return profile is int and profile >= 0 and profile < Truck.PROFILES.size() \
				and fleet.count(profile) == 1) \
		and (Truck.STARTER in fleet or Truck.COMPACT in fleet) \
		and active is int and active in fleet


## Per-truck kit: {profile: {"upgrades": [ids], "paint": colour index, "condition": 0 to 100}}.
## Saves from before upgrades have no garage, which reads as no upgrades, factory paint and
## condition 100 on every truck.
func _valid_garage(state: Dictionary) -> bool:
	var garage: Variant = state.get("garage", {})
	if not garage is Dictionary:
		return false
	for profile: Variant in garage:
		var kit: Variant = garage[profile]
		if not profile is int or profile < 0 or profile >= Truck.PROFILES.size() or not kit is Dictionary:
			return false
		var fitted: Variant = kit.get("upgrades", [])
		if not fitted is Array or not fitted.all(func(id: Variant) -> bool:
				return id is String and Economy.UPGRADES.has(id) and fitted.count(id) == 1):
			return false
		var paint: Variant = kit.get("paint", 0)
		if not paint is int or paint < 0 or paint >= TruckPaint.count(profile):
			return false
		var condition: Variant = kit.get("condition", 100)
		if not condition is int or condition < 0 or condition > 100:
			return false
	return true


func _valid_receipt(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for field: String in ["day", "delivered", "total", "labour", "bonus", "charges", "net"]:
		if not value.get(field) is int:
			return false
	var id: Variant = value.get("contract")
	return id is String and (Contracts.BOOK.has(id) or (id.begins_with("shift_") and id.length() == 38)) \
		and value.get("customer") is String \
		and value.get("reason") is String and value.get("losses") is Array and value.get("turn_credit", 0) is int \
		and value.get("event_pay", 0) is int and value.get("event_note", "") is String \
		and value.get("condition_pay", 0) is int and value.get("wear", 0) is int \
		and value.get("truck_condition", 100) is int and value.get("wear_cost", 0) is int


func day() -> int:
	return _state.day


func cash() -> int:
	return _state.cash


func truck() -> int:
	return _state.get("truck", Truck.STARTER)


func owns(profile: int) -> bool:
	return profile in _state.get("fleet", [Truck.STARTER])


## Upgrades, paint and condition on an owned truck: {"upgrades": [ids], "paint": colour index,
## "condition": 0 to 100}. Rentals and trucks not in the fleet have none and full condition.
func truck_kit(profile: int) -> Dictionary:
	if not owns(profile):
		return {"upgrades": [], "paint": 0, "condition": 100}
	var kit: Dictionary = _state.get("garage", {}).get(profile, {})
	return {"upgrades": kit.get("upgrades", []).duplicate(), "paint": kit.get("paint", 0),
		"condition": kit.get("condition", 100), "clean": kit.get("clean", false),
		"beacon": kit.get("beacon", false), "stripes": kit.get("stripes", false)}


func condition(profile: int) -> int:
	return truck_kit(profile).condition


func service_price(profile: int) -> int:
	return Economy.service_price(profile, condition(profile))


## Restores an owned truck to condition 100 at the Dealer.
func service(profile: int) -> Error:
	if not can_change_truck() or not owns(profile) or condition(profile) >= 100:
		return ERR_INVALID_PARAMETER
	var price := service_price(profile)
	if cash() < price:
		return ERR_UNAVAILABLE
	var next := _state.duplicate(true)
	next.cash -= price
	_garage_entry(next, profile).condition = 100
	return _commit(next)


func has_upgrade(profile: int, id: String) -> bool:
	return id in truck_kit(profile).upgrades


func buy_upgrade(profile: int, id: String) -> Error:
	if not can_change_truck() or not owns(profile) or not Economy.UPGRADES.has(id) or has_upgrade(profile, id):
		return ERR_INVALID_PARAMETER
	var price := Economy.upgrade_price(id, profile)
	if cash() < price:
		return ERR_UNAVAILABLE
	var next := _state.duplicate(true)
	next.cash -= price
	var kit := _garage_entry(next, profile)
	kit.upgrades = kit.get("upgrades", []) + [id]
	return _commit(next)


func repaint(profile: int, index: int) -> Error:
	if not can_change_truck() or not owns(profile) or index < 0 or index >= TruckPaint.count(profile) \
			or truck_kit(profile).paint == index:
		return ERR_INVALID_PARAMETER
	var price := Economy.paint_price(profile)
	if cash() < price:
		return ERR_UNAVAILABLE
	var next := _state.duplicate(true)
	next.cash -= price
	_garage_entry(next, profile).paint = index
	return _commit(next)


static func _garage_entry(state: Dictionary, profile: int) -> Dictionary:
	var garage: Dictionary = state.get("garage", {})
	state.garage = garage
	if not garage.has(profile):
		garage[profile] = {"upgrades": [], "paint": 0}
	return garage[profile]


func can_change_truck() -> bool:
	return not _state.invoice_pending and accepted().is_empty()


func buy_compact(trade: bool) -> Error:
	if not can_change_truck() or owns(Truck.COMPACT) or (trade and not owns(Truck.STARTER)):
		return ERR_INVALID_PARAMETER
	var price := COMPACT_PRICE - MINI_TRADE if trade else COMPACT_PRICE
	if cash() < price:
		return ERR_UNAVAILABLE
	var next := _state.duplicate(true)
	next.cash -= price
	next.fleet = next.get("fleet", [Truck.STARTER])
	if trade:
		# The Mini goes back to the dealer with its upgrades and paint. The trade credit is the same.
		next.fleet.erase(Truck.STARTER)
		next.get("garage", {}).erase(Truck.STARTER)
	next.fleet.append(Truck.COMPACT)
	next.truck = Truck.COMPACT
	return _commit(next)


func buy_counterbalance() -> Error:
	return _buy_expansion_truck(Truck.COUNTERBALANCE)


func buy_reach() -> Error:
	return _buy_expansion_truck(Truck.REACH)


func buy_pneumatic() -> Error:
	return _buy_expansion_truck(Truck.PNEUMATIC)


func buy_stand_up() -> Error:
	return _buy_expansion_truck(Truck.STAND_UP)


func buy_rough_terrain(profile: int) -> Error:
	match profile:
		Truck.ROUGH_NIMBLE:
			return _buy_expansion_truck(profile)
		Truck.ROUGH_HEAVY:
			return _buy_expansion_truck(profile)
	return ERR_INVALID_PARAMETER


func buy_industrial(profile: int) -> Error:
	if profile in [Truck.INDUSTRIAL, Truck.HANDLER]:
		return _buy_expansion_truck(profile)
	return ERR_INVALID_PARAMETER


func _buy_expansion_truck(profile: int) -> Error:
	var price := Economy.price(profile)
	if not can_change_truck() or day() < Economy.dealer_day(profile) or owns(profile):
		return ERR_INVALID_PARAMETER
	if cash() < price:
		return ERR_UNAVAILABLE
	var next := _state.duplicate(true)
	next.cash -= price
	next.fleet = next.get("fleet", [Truck.STARTER])
	next.fleet.append(profile)
	next.truck = profile
	return _commit(next)


func select_truck(profile: int) -> Error:
	if not can_change_truck() or not owns(profile):
		return ERR_INVALID_PARAMETER
	var next := _state.duplicate(true)
	next.truck = profile
	return _commit(next)


func offers() -> Array:
	return _state.offers


func quote(id: String, ignore_cash := false) -> Dictionary:
	if not accepted().is_empty() and accepted() == id and _state.has("booking"):
		return _state.booking
	var offer := contract_for(id)
	if offer.is_empty() or not offer.has("callout"):
		return {}
	if Contracts.equipment_requirement(offer, truck()).is_empty():
		return Economy.equipment_quote(offer, truck(), false, condition(truck()))
	var best := {}
	for profile: int in Economy.STOCK:
		if day() < Economy.dealer_day(profile) or not Contracts.equipment_requirement(offer, profile).is_empty():
			continue
		var candidate := Economy.equipment_quote(offer, profile, not owns(profile), condition(profile))
		if ignore_cash or candidate.rental <= cash() or candidate.rental == 0:
			if best.is_empty() or candidate.net > best.net:
				best = candidate
	return best


func can_book(id: String) -> bool:
	var offer := contract_for(id)
	return not offer.is_empty() and (not quote(id).is_empty() if offer.has("callout") else
		Contracts.equipment_requirement(offer, truck()).is_empty())


func can_pass_day() -> bool:
	if not can_change_truck():
		return false
	for id: String in offers():
		if can_book(id):
			return false
		var offer := contract_for(id)
		if offer.has("callout"):
			continue
		for profile: int in _state.get("fleet", [Truck.STARTER]):
			if Contracts.equipment_requirement(offer, profile).is_empty():
				return false
	return true


func pass_day() -> Error:
	if not can_pass_day():
		return ERR_UNAVAILABLE
	var next := _state.duplicate(true)
	var taken := _holt_takes(next, "")
	next.day += 1
	var met := _new_board(next)
	_post_messages(next, {}, {}, [], met, taken)
	return _commit(next)


func accepted() -> String:
	return _state.accepted


func pending_invoice() -> Dictionary:
	return _state.receipts.back() if _state.invoice_pending else {}


static func best_key(contract: Dictionary) -> String:
	return "%s@%s" % [contract.get("family", contract.get("id", "")), JobBoard.site_of(contract)]


## Best stars and fastest complete time for this job family and site, or empty before a graded shift.
func best(contract: Dictionary) -> Dictionary:
	return _state.get("bests", {}).get(best_key(contract), {})


func _record_best(state: Dictionary, contract: Dictionary, receipt: Dictionary) -> void:
	var key := best_key(contract)
	var bests: Dictionary = state.get("bests", {})
	var previous: Dictionary = bests.get(key, {})
	var record := {"stars": maxi(previous.get("stars", 0), receipt.stars)}
	if previous.has("time"):
		record.time = previous.time
	if receipt.stars > 0:
		record.time = minf(record.get("time", INF), float(receipt.time))
	bests[key] = record
	state.bests = bests


func orientation_pending() -> bool:
	return error == OK and _state.get("orientation", ORIENTATION_DONE) == ORIENTATION_PENDING


## Marks Orientation done and pays for it, without touching the day, board or receipts.
func finish_orientation(pay: int) -> Error:
	if not orientation_pending():
		return ERR_INVALID_PARAMETER
	var next := _state.duplicate(true)
	next.orientation = ORIENTATION_DONE
	next.cash += maxi(0, pay)
	return _commit(next)


## True once a first-time hint has shown, or when an earlier shift already used the mechanic.
func hint_seen(key: String) -> bool:
	if _state.get("hints_seen", {}).has(key):
		return true
	if _met_mechanics.is_empty():
		_met_mechanics[""] = true
		for receipt: Dictionary in _state.receipts:
			for met: String in Hints.mechanics(contract_for(receipt.contract)):
				_met_mechanics[met] = true
	return _met_mechanics.has(key)


func mark_hint(key: String) -> Error:
	if error != OK or _state.get("hints_seen", {}).has(key):
		return OK
	var next := _state.duplicate(true)
	var seen: Dictionary = next.get("hints_seen", {})
	seen[key] = true
	next.hints_seen = seen
	return _commit(next)


## Standing from 0 to 5 for a customer. Clients you haven't worked for yet are at the default.
func standing(customer: String) -> int:
	return Clients.standing(_state.get("clients", {}), customer)


func quiet(customer: String) -> bool:
	return Clients.quiet(_state.get("clients", {}), customer, day())


## Customers seen on a board so far, Cedar first, then by name.
func clients() -> Array:
	var names: Array = _state.get("clients", {}).keys()
	names.sort_custom(func(a: String, b: String) -> bool:
		return a == Contracts.CEDAR_ROUTE.customer or (b != Contracts.CEDAR_ROUTE.customer and a < b))
	return names


## Your record against Holt Lifting: quotes won and lost, two-crew shifts won, lost and tied.
func holt_record() -> Dictionary:
	return Holt.record(_state.get("holt", {}))


## Saved messages, oldest first.
func messages() -> Array:
	return _state.get("messages", [])


## Messages that arrived with today's board.
func todays_messages() -> Array:
	return messages().filter(func(message: Dictionary) -> bool: return message.day == day())


static func _cedar_progress(receipts: Array) -> int:
	var clean := 0
	for receipt: Dictionary in receipts:
		if receipt.customer == Contracts.CEDAR_ROUTE.customer and receipt.contract != Contracts.CEDAR_ROUTE.id \
				and receipt.delivered == receipt.total and receipt.charges == 0:
			clean += 1
			if clean == CEDAR_CLEAN_SHIFTS:
				break
	return clean


func customer_note(contract: Dictionary) -> String:
	for index: int in range(_state.receipts.size() - 1, -1, -1):
		var receipt: Dictionary = _state.receipts[index]
		if receipt.customer == contract.customer:
			if receipt.delivered == receipt.total and receipt.charges == 0:
				return "Good work last time. " + contract.brief
			if receipt.charges > 0:
				return "Watch the stock today. " + contract.brief
			return "We have another load for you. " + contract.brief
	return contract.brief


func accept(id: String, use_quoted_truck := false, replace_booking := false) -> Error:
	if _state.invoice_pending or id not in offers() or (not replace_booking and accepted() not in ["", id]):
		return ERR_INVALID_PARAMETER
	if accepted() == id:
		return OK
	var contract := contract_for(id)
	var booking := quote(id)
	if not use_quoted_truck and not Contracts.equipment_requirement(contract, truck()).is_empty():
		return ERR_UNAVAILABLE
	if not can_book(id):
		return ERR_UNAVAILABLE
	var next := _state.duplicate(true)
	next.accepted = id
	next.erase("wallet_adjustment")
	next.erase("booking")
	if contract.has("callout"):
		next.booking = booking
		next.cash -= booking.rental
	return _commit(next)


func settle(id: String, shift_day: int, invoice: Dictionary) -> Error:
	if shift_day != day() or id != accepted() or id.is_empty():
		return ERR_INVALID_PARAMETER
	var next := _state.duplicate(true)
	var receipt := invoice.duplicate(true)
	receipt.day = shift_day
	receipt.contract = id
	var contract := contract_for(id)
	receipt.customer = contract.customer
	var booking: Dictionary = next.get("booking", {})
	if not booking.is_empty():
		receipt.merge(Economy.settlement(contract, booking, receipt.delivered, receipt.bonus,
			receipt.get("turn_credit", 0), receipt.charges, receipt.get("crew_bonus", 0),
			receipt.get("event_pay", 0)), true)
	next.erase("booking")
	_apply_wear(next, receipt, booking)
	if Economy.graded(contract) and receipt.get("stars") is int and receipt.get("time") is float:
		_record_best(next, contract, receipt)
	next.invoice_shift = contract if next.board.has(id) else {}
	if next.get("save_version", 1) < SAVE_VERSION:
		_migrate_clients(next)
	next.receipts.append(receipt)
	var taken := _holt_takes(next, id)
	if receipt.get("crew", "") in [Holt.WON, Holt.LOST, Holt.TIED]:
		next.holt["crews_" + str(receipt.crew)] += 1
	next.day += 1
	next.cash += int(receipt.net) + int(booking.get("rental", 0))
	var moved := Clients.apply(next.clients, receipt.customer, Clients.change(receipt), next.day)
	receipt.standing_moved = moved
	if moved[0] < Clients.REGULAR and moved[1] == Clients.REGULAR:
		receipt.standing_earned = true
	var met := _new_board(next)
	_post_messages(next, receipt, contract, moved, met, taken)
	next.accepted = ""
	next.invoice_pending = true
	return _commit(next)


## Wears the owned truck that worked the shift by the invoice's wear points and records its
## new condition on the receipt. Rentals don't wear. This runs once, when the invoice is settled.
func _apply_wear(next: Dictionary, receipt: Dictionary, booking: Dictionary) -> void:
	var points: int = maxi(0, int(receipt.get("wear", 0)))
	receipt.erase("wear")
	var profile: int = booking.get("truck", next.get("truck", Truck.STARTER))
	if booking.get("rental", 0) > 0 or profile not in next.get("fleet", [Truck.STARTER]):
		return
	var kit := _garage_entry(next, profile)
	var before: int = kit.get("condition", 100)
	kit.condition = maxi(0, before - points)
	if points > 0:
		kit.clean = false
	receipt.wear = before - kit.condition
	receipt.truck_condition = kit.condition


func acknowledge_invoice() -> Error:
	if not _state.invoice_pending:
		return ERR_INVALID_PARAMETER
	var next := _state.duplicate(true)
	next.invoice_pending = false
	next.invoice_shift = {}
	if not next.has("economy_version"):
		_migrate_wallet(next)
		if next.board.is_empty() and not next.offers.is_empty():
			_new_board(next)
	return _commit(next)


func _commit(next: Dictionary) -> Error:
	if not _valid_company(next):
		return ERR_INVALID_DATA
	var save := ConfigFile.new()
	save.set_value("career", "state", next)
	var temporary := _path + ".new"
	var result := save.save(temporary)
	if result == OK:
		result = DirAccess.rename_absolute(temporary, _path)
	if result == OK:
		_state = next
	else:
		DirAccess.remove_absolute(temporary)
	return result


const Campaign := preload("res://scripts/campaign.gd")


func company() -> Dictionary:
	var data: Dictionary = _state.get("company", {}).duplicate(true)
	data.merge({"version": 1, "entry": 1, "done": [], "scores": {}, "permits": [], "awards": [],
		"fittings": [], "history": [], "active": {}, "receipt": {}, "safe": 0, "fleet": [Truck.STARTER]})
	for profile: int in _state.get("fleet", [Truck.STARTER]):
		if profile not in data.fleet:
			data.fleet.append(profile)
	return data


func _save_company(data: Dictionary, amount := 0) -> Error:
	var next := _state.duplicate(true)
	next.company = data
	next.cash += amount
	return _commit(next)


func later_start() -> int:
	if _state.has("company") or orientation_pending() or day() < 6 or not can_change_truck():
		return 1
	if owns(Truck.HANDLER):
		return 45
	if owns(Truck.INDUSTRIAL) or owns(Truck.ROUGH_HEAVY):
		return 34
	if owns(Truck.REACH) or owns(Truck.PNEUMATIC) or owns(Truck.ROUGH_NIMBLE):
		return 23
	return 12


func start_at_fleet() -> Error:
	var data := company()
	data.entry = later_start()
	if data.entry == 1:
		return ERR_UNAVAILABLE
	data.permits = data.fleet.filter(owns)
	return _save_company(data)


func story_order(id: int, handling: Dictionary) -> Dictionary:
	var order := Campaign.mission(id, handling)
	if order.is_empty() or order.profile < 0:
		return {}
	if id in [44, 58]:
		order.next_leg = Campaign.handover(order)
		order.next_leg.kit = truck_kit(order.next_leg.profile)
		order.next_leg.quote = Economy.equipment_quote(order.next_leg, order.next_leg.profile, false, order.next_leg.kit.condition)
		if id == 58:
			for key: String in ["pickups", "drops", "numbers"]:
				order[key] = order[key].slice(0, 1)
			Economy.price_offer(order)
			order.target *= handling.get("target_scale", 1.0)
	order.kit = truck_kit(order.profile)
	if id != 1:
		order.quote = Economy.equipment_quote(order, order.profile, false, order.kit.condition)
	return order


func book_story(id: int, handling: Dictionary) -> Error:
	var data := company()
	if not can_change_truck() or not data.active.is_empty() or not data.receipt.is_empty():
		return ERR_BUSY
	if id not in Campaign.available(data.done, data.entry) and id not in data.done:
		return ERR_UNAVAILABLE
	var order := story_order(id, handling)
	if order.is_empty():
		return ERR_INVALID_DATA
	order.replay = id in data.done
	order.booking_id = "%02d-%d" % [id, data.history.size()]
	data.active = order
	var next := _state.duplicate(true)
	next.company = data
	next.orientation = ORIENTATION_DONE
	return _commit(next)


func leave_story(skip_intro := false) -> Error:
	var data := company()
	if skip_intro:
		if not data.active.is_empty() and data.active.mission != 1:
			return ERR_BUSY
		if 1 not in data.done:
			data.done.append(1)
	data.active = {}
	var next := _state.duplicate(true)
	next.company = data
	next.orientation = ORIENTATION_DONE
	return _commit(next)


func acknowledge_story() -> Error:
	var data := company()
	data.receipt = {}
	return _save_company(data)


const FITTINGS := {"Yard lights": 250, "Extra bay": 480, "Tool cabinet": 180, "Company stripes": 150}


func fit_yard(item: String) -> Error:
	var data := company()
	if not FITTINGS.has(item) or item in data.fittings or cash() < FITTINGS[item] or not can_change_truck():
		return ERR_UNAVAILABLE
	data.fittings.append(item)
	return _save_company(data, -FITTINGS[item])


## The booking and all of its rewards move to history in one atomic save.
func finish_story(booking_id: String, invoice: Dictionary) -> Error:
	var data := company()
	var job: Dictionary = data.active
	if job.is_empty() or job.booking_id != booking_id or not can_change_truck():
		return ERR_INVALID_PARAMETER
	var id: int = job.mission
	var result := invoice.duplicate(true)
	var complete: bool = result.delivered >= job.pickups.size() and result.get("base_complete", true)
	var next := _state.duplicate(true)
	result.merge({"booking_id": booking_id, "mission": id, "profile": job.profile, "complete": complete,
		"customer": job.customer, "day": day(), "contract": job.id, "replay": job.replay}, true)
	if complete and job.has("next_leg"):
		var second: Dictionary = job.next_leg
		second.replay = job.replay
		second.booking_id = booking_id + "-2"
		second.first_leg = result
		data.active = second
		return _save_company(data)
	if job.has("first_leg"):
		var first: Dictionary = job.first_leg
		if not job.replay:
			_apply_wear(next, first, {"truck": first.profile})
		for key: String in ["time", "target", "labour", "bonus", "net", "callout", "transport", "running",
				"condition_pay", "delivered", "total", "charges", "drops"]:
			result[key] = result.get(key, 0) + first.get(key, 0)
		result.stars = mini(result.stars, first.stars)
		if first.has("incident"):
			result.incident = first.incident
		if complete and first.profile not in data.permits:
			data.permits.append(first.profile)
	if complete:
		if id not in data.done:
			data.done.append(id)
		if job.profile not in data.permits:
			data.permits.append(job.profile)
		var key := "%d/%s" % [id, "assisted" if job.handling.get("assisted", false) else "manual"]
		var best: Dictionary = data.scores.get(key, {})
		data.scores[key] = {"stars": maxi(result.get("stars", 0), best.get("stars", 0)),
			"time": minf(result.time, best.get("time", INF))}
	if job.replay:
		result.net = 0
	elif id == 1:
		result.net = 150 if complete else 0
		result.extra = job.get("extra", false)
		if result.extra:
			result.net = (125 if result.has("best_move") else 100) if complete else 0
	else:
		if not complete:
			# Only the completed order pays. No repeatable partial-work income.
			result.unfinished = maxi(result.net, 0)
			result.net -= result.unfinished
		_apply_wear(next, result, {"truck": job.profile})
		next.day += 1
		Clients.meet(next.clients, job.customer)
		result.standing_moved = Clients.apply(next.clients, job.customer, Clients.change(result), next.day)
		var taken := _holt_takes(next, "")
		var met := _new_board(next)
		_post_messages(next, result, job, result.standing_moved, met, taken)
		data.safe = data.safe + 1 if complete and result.get("wear", 0) == 0 else 0
	if id == 1 and not job.replay:
		result.labour = result.net
		result.bonus = 0
	var earned := {"Thread the Needle": result.get("best_move") == "Tight fit",
		"Mint Condition": data.safe >= 10, "Gravity Assisted": complete and result.get("drops", 0) > 0,
		"That's Coming Out of Your Pay": result.charges >= 500,
		"David and Goliath": job.profile == Truck.STARTER and result.get("crew") == Holt.WON,
		"Fully Equipped": data.fleet.size() == Truck.PROFILES.size()}
	for award: String in earned:
		if earned[award] and award not in data.awards:
			data.awards.append(award)
	next.cash += result.net
	data.history.append({"id": id, "profile": job.profile, "net": result.net, "complete": complete})
	data.receipt = result
	data.active = {}
	next.company = data
	return _commit(next)


## Start a separate optional lift after the first van has paid.
func take_extra(handling: Dictionary) -> Error:
	var data := company()
	if not data.active.is_empty() or data.receipt.get("mission") != 1 or not data.receipt.get("complete", false) \
			or data.receipt.get("replay", false) or data.get("extra_taken", false):
		return ERR_UNAVAILABLE
	var job := Campaign.mission(1, handling)
	job.extra = true
	job.name = "One more pallet"
	job.brief = "Take the side aisle. There’s a bonus for a gentle landing."
	job.pickups = [Vector3(-6.60, 0, -3.3)]
	job.start = Vector3(0, 0.407, 6.0)
	job.rate = 100
	job.replay = false
	job.booking_id = "extra-%d" % data.history.size()
	data.active = job
	data.extra_taken = true
	data.receipt = {}
	return _save_company(data)


func _valid_company(state: Dictionary) -> bool:
	if not state.has("company"):
		return true
	var record: Variant = state.company
	if not record is Dictionary or record.get("version") != 1:
		return false
	for field: String in ["done", "history", "fleet", "permits", "awards", "fittings"]:
		if not record.get(field) is Array:
			return false
	for field: String in ["active", "receipt", "scores"]:
		if not record.get(field) is Dictionary:
			return false
	if record.get("entry", 1) not in [1, 12, 23, 34, 45]:
		return false
	for id: Variant in record.done:
		if not id is int or id < 1 or id >= Campaign.JOBS.size():
			return false
	for profile: Variant in record.permits + record.fleet:
		if not profile is int or profile < 0 or profile >= Truck.PROFILES.size():
			return false
	for run: Variant in record.history:
		if not run is Dictionary or run.get("id") not in range(1, Campaign.JOBS.size()) \
				or run.get("profile") not in range(Truck.PROFILES.size()) or not run.get("net") is int:
			return false
	var active: Dictionary = record.active
	var receipt: Dictionary = record.receipt
	if not active.is_empty() and not receipt.is_empty():
		return false
	for entry: Dictionary in [active, receipt]:
		if entry.is_empty():
			continue
		if entry.get("mission") not in range(1, Campaign.JOBS.size()) or entry.get("profile") not in range(Truck.PROFILES.size()) \
				or not entry.get("booking_id") is String or not entry.get("replay") is bool:
			return false
	if not active.is_empty():
		if active.get("revision") != Campaign.REVISION or not active.get("handling") is Dictionary:
			return false
		for key: String in ["name", "id", "brief", "customer", "deadline", "rate", "mass", "start", "kind"]:
			if not active.has(key):
				return false
		for key: String in ["pickups", "drops", "numbers"]:
			if not active.get(key) is Array or active[key].is_empty() or active[key].size() != active.pickups.size():
				return false
		if active.has("checkpoint"):
			var point: Variant = active.checkpoint
			if not point is Dictionary or not point.get("truck") is Transform3D or not point.get("elapsed") is float:
				return false
			for key: String in ["poses", "stamped", "tags", "status", "settled"]:
				if not point.get(key) is Array or point[key].size() != active.pickups.size():
					return false
			for pose: Variant in point.poses:
				if not pose is Transform3D or not pose.is_finite():
					return false
			for key: String in ["wear", "contacts", "drops"]:
				if not point.get(key) is int:
					return false
			if not point.get("consumed") is Dictionary or not point.get("incident") is String:
				return false
	if not receipt.is_empty():
		for key: String in ["complete", "net", "total", "delivered", "reason"]:
			if not receipt.has(key):
				return false
	return true


func save_progress(booking: String, point: Dictionary) -> Error:
	var data := company()
	if data.active.get("booking_id") != booking:
		return ERR_INVALID_PARAMETER
	if point.is_empty():
		data.active.erase("checkpoint")
	else:
		data.active.checkpoint = point
	return _save_company(data)


const TRIM_PRICES := {"stripes": 150, "beacon": 175, "clean": 20}


func fit_trim(profile: int, trim: String) -> Error:
	if not TRIM_PRICES.has(trim) or not can_change_truck() or not owns(profile):
		return ERR_INVALID_PARAMETER
	if cash() < TRIM_PRICES[trim] or truck_kit(profile).get(trim, false):
		return ERR_UNAVAILABLE
	var next := _state.duplicate(true)
	var kit := _garage_entry(next, profile)
	kit[trim] = true
	next.cash -= TRIM_PRICES[trim]
	return _commit(next)
