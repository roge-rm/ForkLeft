extends RefCounted

const Contracts := preload("res://scripts/contracts.gd")
const SAVE_PATH := "user://career.cfg"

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
	elif error == ERR_FILE_NOT_FOUND:
		error = _commit({"day": 1, "cash": 0, "offers": Contracts.offers_for(1), "accepted": "",
			"receipts": [], "invoice_pending": false})


func _valid(state: Dictionary) -> bool:
	return state.get("day") is int and state.day >= 1 and state.get("cash") is int \
		and state.get("offers") is Array and state.offers.size() in range(1, 4) \
		and state.offers.all(func(id: Variant) -> bool: return Contracts.BOOK.has(id)) \
		and (state.get("accepted") == "" or state.get("accepted") in state.offers) \
		and state.get("receipts") is Array and state.receipts.all(_valid_receipt) \
		and state.get("invoice_pending") is bool \
		and (not state.invoice_pending or not state.receipts.is_empty())


func _valid_receipt(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for field: String in ["day", "delivered", "total", "labour", "bonus", "charges", "net"]:
		if not value.get(field) is int:
			return false
	return Contracts.BOOK.has(value.get("contract")) and value.get("customer") is String \
		and value.get("reason") is String and value.get("losses") is Array


func day() -> int:
	return _state.day


func cash() -> int:
	return _state.cash


func offers() -> Array:
	return _state.offers


func accepted() -> String:
	return _state.accepted


func pending_invoice() -> Dictionary:
	return _state.receipts.back() if _state.invoice_pending else {}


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
