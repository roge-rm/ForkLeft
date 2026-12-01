extends RefCounted

const Contracts := preload("res://scripts/contracts.gd")
const Truck := preload("res://scripts/truck.gd")
const SAVE_PATH := "user://career.cfg"
const COMPACT_PRICE := 1550
const COUNTERBALANCE_PRICE := 2150
const REACH_PRICE := 2700
const PNEUMATIC_PRICE := 3350
const TIMBER_NIMBLE_PRICE := 3825
const TIMBER_HEAVY_PRICE := 4600
const STAND_UP_PRICE := 2950
const MINI_TRADE := 450
const CEDAR_CLEAN_SHIFTS := 3

var error: Error = OK
var _path: String
var _state: Dictionary


func _init(path: String) -> void:
	_path = path
	var save := ConfigFile.new()
	error = save.load(_path)
	if error == OK:
		var state: Variant = save.get_value("career", "state", {})
		if not state is Dictionary or not _valid(state):
			error = ERR_INVALID_DATA
		else:
			_state = state
			if state.day >= Contracts.EXPANSION_DAY and state.accepted.is_empty():
				state.offers = Contracts.offers_for(state.day)
			elif state.day >= 3 and Contracts.MACHINE_SHOP.id not in state.offers:
				_state.offers.append(Contracts.MACHINE_SHOP.id)
			_add_standing_offer(_state)
	elif error == ERR_FILE_NOT_FOUND:
		error = _commit({"day": 1, "cash": 0, "offers": Contracts.offers_for(1), "accepted": "",
			"receipts": [], "invoice_pending": false})


func _valid(state: Dictionary) -> bool:
	return state.get("day") is int and state.day >= 1 and state.get("cash") is int \
		and state.get("offers") is Array and state.offers.size() in range(1, 6) \
		and state.offers.all(func(id: Variant) -> bool: return Contracts.BOOK.has(id)) \
		and (state.get("accepted") == "" or state.get("accepted") in state.offers) \
		and state.get("receipts") is Array and state.receipts.all(_valid_receipt) \
		and state.get("invoice_pending") is bool \
		and (not state.invoice_pending or not state.receipts.is_empty()) \
		and _valid_fleet(state)


func _valid_fleet(state: Dictionary) -> bool:
	var fleet: Variant = state.get("fleet", [Truck.STARTER])
	var active: Variant = state.get("truck", Truck.STARTER)
	return fleet is Array and fleet.size() in range(1, Truck.PROFILES.size() + 1) \
		and fleet.all(func(profile: Variant) -> bool:
			return profile is int and profile >= 0 and profile < Truck.PROFILES.size() \
				and fleet.count(profile) == 1) \
		and (Truck.STARTER in fleet or Truck.COMPACT in fleet) \
		and active is int and active in fleet \
		and (state.accepted.is_empty() or Contracts.equipment_requirement(Contracts.BOOK[state.accepted], active).is_empty())


func _valid_receipt(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for field: String in ["day", "delivered", "total", "labour", "bonus", "charges", "net"]:
		if not value.get(field) is int:
			return false
	return Contracts.BOOK.has(value.get("contract")) and value.get("customer") is String \
		and value.get("reason") is String and value.get("losses") is Array and value.get("turn_credit", 0) is int


func day() -> int:
	return _state.day


func cash() -> int:
	return _state.cash


func truck() -> int:
	return _state.get("truck", Truck.STARTER)


func owns(profile: int) -> bool:
	return profile in _state.get("fleet", [Truck.STARTER])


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
		next.fleet.erase(Truck.STARTER)
	next.fleet.append(Truck.COMPACT)
	next.truck = Truck.COMPACT
	return _commit(next)


func buy_counterbalance() -> Error:
	return _buy_expansion_truck(Truck.COUNTERBALANCE, COUNTERBALANCE_PRICE, Contracts.EXPANSION_DAY)


func buy_reach() -> Error:
	return _buy_expansion_truck(Truck.REACH, REACH_PRICE, Contracts.REACH_DAY)


func buy_pneumatic() -> Error:
	return _buy_expansion_truck(Truck.PNEUMATIC, PNEUMATIC_PRICE, Contracts.PNEUMATIC_DAY)


func buy_stand_up() -> Error:
	return _buy_expansion_truck(Truck.STAND_UP, STAND_UP_PRICE, Contracts.STAND_UP_DAY)


func buy_rough_terrain(profile: int) -> Error:
	match profile:
		Truck.ROUGH_NIMBLE:
			return _buy_expansion_truck(profile, TIMBER_NIMBLE_PRICE, Contracts.TIMBER_NIMBLE_DAY)
		Truck.ROUGH_HEAVY:
			return _buy_expansion_truck(profile, TIMBER_HEAVY_PRICE, Contracts.TIMBER_HEAVY_DAY)
	return ERR_INVALID_PARAMETER


func _buy_expansion_truck(profile: int, price: int, available_day: int) -> Error:
	if not can_change_truck() or day() < available_day or owns(profile):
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


func accepted() -> String:
	return _state.accepted


func pending_invoice() -> Dictionary:
	return _state.receipts.back() if _state.invoice_pending else {}


func cedar_progress() -> int:
	return _cedar_progress(_state.receipts)


func _cedar_progress(receipts: Array) -> int:
	var clean := 0
	for receipt: Dictionary in receipts:
		if receipt.customer == Contracts.CEDAR_ROUTE.customer and receipt.contract != Contracts.CEDAR_ROUTE.id \
				and receipt.delivered == receipt.total and receipt.charges == 0:
			clean += 1
			if clean == CEDAR_CLEAN_SHIFTS:
				break
	return clean


func _add_standing_offer(state: Dictionary) -> void:
	if Contracts.CEDAR_ROUTE.id not in state.offers and _cedar_progress(state.receipts) == CEDAR_CLEAN_SHIFTS:
		state.offers.append(Contracts.CEDAR_ROUTE.id)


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


func accept(id: String) -> Error:
	if _state.invoice_pending or id not in offers() or accepted() not in ["", id]:
		return ERR_INVALID_PARAMETER
	if accepted() == id:
		return OK
	if not Contracts.equipment_requirement(Contracts.BOOK[id], truck()).is_empty():
		return ERR_UNAVAILABLE
	var next := _state.duplicate(true)
	next.accepted = id
	return _commit(next)


func settle(id: String, shift_day: int, invoice: Dictionary) -> Error:
	if shift_day != day() or id != accepted() or id.is_empty():
		return ERR_INVALID_PARAMETER
	var next := _state.duplicate(true)
	var receipt := invoice.duplicate(true)
	receipt.day = shift_day
	receipt.contract = id
	receipt.customer = Contracts.BOOK[id].customer
	next.receipts.append(receipt)
	next.day += 1
	next.cash += int(receipt.net)
	next.offers = Contracts.offers_for(next.day)
	_add_standing_offer(next)
	if Contracts.CEDAR_ROUTE.id in next.offers and Contracts.CEDAR_ROUTE.id not in offers():
		receipt.standing_earned = true
	next.accepted = ""
	next.invoice_pending = true
	return _commit(next)


func acknowledge_invoice() -> Error:
	var next := _state.duplicate(true)
	next.invoice_pending = false
	return _commit(next)


func _commit(next: Dictionary) -> Error:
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
