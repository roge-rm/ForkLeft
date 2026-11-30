extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Dispatch := preload("res://scripts/dispatch.gd")
const Career := preload("res://scripts/career.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Truck := preload("res://scripts/truck.gd")
const Sound := preload("res://scripts/work_audio_clips.gd").Sound

var _game: Dispatch
var _path := "user://compact-career-%d.cfg" % Time.get_ticks_usec()
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(800, 450)
	var options := ConfigFile.new()
	options.set_value("play", "music", false)
	options.save(_path + ".options")
	await _trade_and_work()
	await _buy_and_keep()
	for name: String in [_path, _path + ".keep", _path + ".options"]:
		DirAccess.remove_absolute(name)
	if _failures == 0:
		print("Compact career passed: legacy save, both purchase paths, eligibility, electric mix and physical shop delivery.")
	quit(mini(_failures, 1))


func _trade_and_work() -> void:
	var career := Career.new(_path)
	_expect(career.buy_compact(false) == ERR_UNAVAILABLE and career.buy_compact(true) == ERR_UNAVAILABLE
		and career.truck() == Truck.STARTER and career.cash() == 0, "Unaffordable purchases leave cash and truck intact")
	_complete_clean(career, Contracts.RECEIVING.id)
	_complete_clean(career, Contracts.SHELF.id)
	_complete_clean(career, Contracts.COLLECTION.id)
	var cash := career.cash()
	var old_save := ConfigFile.new()
	old_save.load(_path)
	var old_state: Dictionary = old_save.get_value("career", "state")
	old_state.offers.erase(Contracts.MACHINE_SHOP.id)
	old_save.set_value("career", "state", old_state)
	old_save.save(_path)

	await _open(_path)
	var job := Contracts.MACHINE_SHOP
	career = _game.career
	_expect(career.day() == 4 and career.cash() == cash and career.truck() == Truck.STARTER
		and career.offers().back() == job.id and "Good work last time" in career.customer_note(Contracts.RECEIVING),
		"An existing career keeps receipts, cash and day and gains the shop offer")
	_game.hud._job_board.pressed.emit()
	_game.hud._contract_buttons.back().pressed.emit()
	await _steps(4)
	_expect(_game.shop.visible and not _game.warehouse.visible and _game.hud._action.disabled
		and "Requires side shift and adjustable fork spacing" in _game.hud._career_note.text,
		"Locked work previews the new location and shows why it is locked")
	_game.hud._action.pressed.emit()
	_expect(career.accept(job.id) == ERR_UNAVAILABLE and career.accepted().is_empty(),
		"A Mini cannot accept the shop job through Dispatch or directly")
	_game.hud._job_board.pressed.emit()
	_game.hud._dealer.pressed.emit()
	_expect(_game.hud._dealer_panel.visible and not _game.hud._action.visible
		and not _game.hud._trade.disabled and _game.hud._buy.disabled, "Dealer shows the affordable trade")
	_game.hud._trade.pressed.emit()
	await _steps(4)
	var traded_cash := cash - (Career.COMPACT_PRICE - Career.MINI_TRADE)
	_expect(career.cash() == traded_cash and career.truck() == Truck.COMPACT and not career.owns(Truck.STARTER)
		and _game.truck.profile_index == Truck.COMPACT and career.buy_compact(true) != OK, "Trading applies the credit once and equips the Compact")
	_game._android_back()
	_game.hud._job_board.pressed.emit()
	_expect(_game.hud._career_panel.visible and not _game.hud._action.disabled, "The job board now offers the unlocked contract")
	var viewport := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	_expect(viewport.encloses(_game.hud._dispatch_panel.get_global_rect()), "Four offers fit the landscape viewport")
	_game.hud._action.pressed.emit()
	await _steps(9)
	_expect(_game.phase == Dispatch.Phase.RUNNING and not career.can_change_truck(), "Shop shift starts and locks the equipment choice")
	await _close()
	await _open(_path)
	career = _game.career
	_expect(career.cash() == traded_cash and career.accepted() == job.id
		and _game.truck.profile_index == Truck.COMPACT and _game.hud._dealer.disabled, "Accepted shop work restarts in the owned Compact")
	_game.hud._job_board.pressed.emit()
	_game.hud._action.pressed.emit()
	await _steps(9)
	_expect(_game.feedback._shop_ambience and _game.shop.has_node("MachineGuard")
		and not _game.shop.equipment.get_node("RollCage").freeze, "Shop has working scenery and its own ambience")
	await _shop_delivery(0, 1.0)
	_game.mast.reset()
	Delivery.reset_body(_game.truck, Vector3(job.drops[1].x, 0.407, job.start.z), false)
	await _steps(10)
	await _shop_delivery(1, -1.0)
	_expect(_game.phase == Dispatch.Phase.FINISHED and _game.shift.invoice.get("delivered") == 2
		and career.pending_invoice().get("labour") == 510 and career.cash() == traded_cash + _game.shift.invoice.get("net", 0),
		"Shop work earns and saves an invoice")
	await _close()


func _shop_delivery(index: int, offset_direction: float) -> void:
	var load := _game.shift.loads[index]
	_expect(load.steel_stillage and absf(load.position.y - 0.48) < 0.025, "Steel stillage rests on its press stand")
	_game.controls.fork_spread = -1.0
	_game.controls.fork_shift = offset_direction
	_game.controls.lift = 1.0
	await _steps(42)
	_game.controls.lift = 0.0
	_game.controls.fork_spread = 0.0
	await _steps(6)
	_game.controls.fork_shift = 0.0
	await _drive(0.26, func() -> bool: return _game.truck.position.z - load.position.z < 1.50)
	_expect(_game.feedback._levels[Sound.ELECTRIC] > 0.02 and _game.feedback._levels[Sound.IDLE] < 0.001,
		"Compact has a moving motor note and no LPG idle")
	await _brake()
	_game.controls.lift = 1.0
	await _steps(20)
	_game.controls.lift = 0.0
	_expect(load.tine_truck == _game.truck and load.position.y > 0.52 and not load.cargo_damaged,
		"Adjusted forks lift the offset stillage at the press (truck %s, load %s)" % [_game.truck.position, load.position])
	await _drive(-0.42, func() -> bool: return _game.truck.position.z > 0.40)
	await _brake()
	_game.controls.lift = -1.0
	await _steps(34)
	_game.controls.lift = 0.0
	await _drive(-0.40, func() -> bool: return load.position.z > Contracts.MACHINE_SHOP.drops[index].z - 0.13)
	await _brake()
	_game.controls.lift = -1.0
	await _steps(38)
	_game.controls.lift = 0.0
	await _drive(-0.23, func() -> bool: return _game.mast.pallet_is_clear(load))
	await _brake()
	await _steps(30)
	_expect(_game.shift.delivered == index + 1 and not load.cargo_damaged,
		"Driven stillage settles in its bay after the forks clear (truck %s, load %s)" % [_game.truck.position, load.position])


func _buy_and_keep() -> void:
	var path := _path + ".keep"
	var career := Career.new(path)
	for id: String in [Contracts.RECEIVING.id, Contracts.SHELF.id, Contracts.COLLECTION.id, Contracts.SHELF.id]:
		_complete_clean(career, id)
	await _open(path)
	career = _game.career
	var cash := career.cash()
	_game.hud._dealer.pressed.emit()
	_expect(not _game.hud._buy.disabled and not _game.hud._trade.disabled, "Dealer offers both routes with enough cash")
	_game.hud._buy.pressed.emit()
	await _steps(4)
	_expect(career.owns(Truck.STARTER) and career.owns(Truck.COMPACT) and career.cash() == cash - Career.COMPACT_PRICE,
		"Full purchase retains the Mini")
	_game.hud._fleet_buttons[Truck.STARTER].pressed.emit()
	await _steps(4)
	_expect(career.truck() == Truck.STARTER and _game.truck.profile_index == Truck.STARTER
		and career.accept(Contracts.MACHINE_SHOP.id) == ERR_UNAVAILABLE, "Using the Mini still limits which jobs you can start")
	await _close()
	career = Career.new(path)
	_expect(career.error == OK and career.owns(Truck.COMPACT) and career.truck() == Truck.STARTER
		and career.cash() == cash - Career.COMPACT_PRICE, "The fleet and selected truck survive reopening")


func _complete_clean(career: Career, id: String) -> void:
	var contract: Dictionary = Contracts.BOOK[id]
	var count: int = contract.pickups.size()
	var labour: int = count * contract.rate
	var invoice := {"reason": "Order complete", "delivered": count, "total": count, "labour": labour,
		"bonus": contract.bonus_cap, "charges": 0, "net": labour + contract.bonus_cap, "losses": []}
	_expect(career.accept(id) == OK and career.settle(id, career.day(), invoice) == OK,
		"Credit a clean shift for %s" % id)
	_expect(career.buy_compact(true) != OK, "Purchases are blocked on the pending invoice")
	career.acknowledge_invoice()


func _drive(pedal: float, reached: Callable) -> void:
	_game.controls.brake = false
	_game.controls.drive = pedal
	for step: int in 800:
		if reached.call():
			return
		await physics_frame
	_expect(false, "Drive target timed out at %s" % str(_game.truck.position))


func _brake() -> void:
	_game.controls.drive = 0.0
	_game.controls.brake = true
	await _steps(30)


func _open(path: String) -> void:
	_game = Main.instantiate()
	_game.options_path = _path + ".options"
	_game.career_path = path
	_game.from_main_menu = true
	root.add_child(_game)
	await _steps(4)


func _close() -> void:
	root.remove_child(_game)
	_game.queue_free()
	await process_frame


func _steps(count: int) -> void:
	for step: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
