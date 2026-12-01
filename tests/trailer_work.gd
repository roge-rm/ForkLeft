extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Contracts := preload("res://scripts/contracts.gd")
const Career := preload("res://scripts/career.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Truck := preload("res://scripts/truck.gd")
const Operator := preload("res://art/kit/operator_art.gd")
const StandUpArt := preload("res://art/kit/stand_up_truck.gd")
const Delivery := preload("res://scripts/delivery.gd")
const CONTRACT := Contracts.TRAILER_LOADING

var _game: Dispatch
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(800, 450)
	for profile: int in [Truck.STAND_UP, Truck.STARTER, Truck.COMPACT]:
		await _test_shift(profile)
	if _failures == 0:
		print("Trailer work passed: dock access, check-in, all three trucks and clean shift credit.")
	quit(mini(_failures, 1))


func _test_shift(profile: int) -> void:
	_game = Main.instantiate()
	var prefix := "user://trailer-%s" % Time.get_ticks_usec()
	_game.options_path = prefix + "-options.cfg"
	_game.career_path = prefix + "-career.cfg"
	var save := ConfigFile.new()
	save.set_value("career", "state", {"day": Contracts.STAND_UP_DAY, "cash": 5000,
		"offers": [Contracts.RETURNS.id],
		"accepted": "", "receipts": [], "invoice_pending": false})
	save.save(_game.career_path)
	root.add_child(_game)
	_expect(CONTRACT.id in _game.career.offers() and CONTRACT.id in Contracts.offers_for(19),
		"Old saves get the repeating trailer job")
	_expect(Contracts.HIGH_BAY.id in _game.career.offers(),
		"Other specialist jobs stay in the rota")
	_game.select_contract(CONTRACT.id)
	await _steps(2)
	if profile != Truck.STARTER:
		_game._buy_career_truck(profile, false)
		await _steps(2)
	if profile == Truck.STAND_UP:
		_expect(_game.career.cash() == 5000 - Career.STAND_UP_PRICE and _game.career.owns(Truck.STARTER),
			"Stand-up purchase retains the Mini")
	_game.hud._job_board.pressed.emit()
	await process_frame
	await process_frame
	var action := _game.hud._action as Button
	_expect(action.is_visible_in_tree() and action.get_global_rect().end.y <= root.get_visible_rect().end.y - 6,
		"Start shift stays inside the landscape viewport")
	_game.start_or_restart()
	await _steps(60)
	var truck := _game.truck as Truck
	var controls = _game.controls
	var mast = _game.mast
	var load := _game.shift.loads[0]
	_expect(truck.profile_index == profile and _game.career.accepted() == CONTRACT.id and truck.global_basis.z.z < -0.99,
		"Booked contract uses the selected truck facing the dock")
	_expect(not _game._can_stamp() and truck.grounded, "Check-in is hidden before a delivery")
	if profile == Truck.STAND_UP:
		_expect(_game._operator._seat == profile and Operator.SEATS[profile].pose == "standing"
			and _game._operator.position.is_equal_approx(StandUpArt.OPERATOR), "Operator stands on the floor plate")
		controls.tilt = 1.0
		await _steps(35)
		_expect(is_equal_approx(mast.tilt, deg_to_rad(5.0)), "Back tilt stops before the forks reach the tires")
		controls.tilt = 0.0
		mast.reset()
	var pickup_z: float = CONTRACT.pickups[0].z + mast.position.z - 0.54
	controls.drive = 0.15
	await _drive_until(func() -> bool: return truck.position.z >= pickup_z, 400)
	controls.drive = 0.0
	controls.brake = true
	await _steps(24)
	controls.lift = 0.60
	await _steps(65)
	controls.lift = 0.0
	_expect(load.tine_truck == truck and load.position.y > 0.10, "First pallet is physically lifted at %s (%s)" % [load.position, truck.position])
	controls.brake = false
	controls.drive = 0.35
	await _drive_until(func() -> bool: return load.position.z >= CONTRACT.drops[0].z - 0.20, 910)
	controls.drive = 0.0
	controls.brake = true
	await _steps(30)
	controls.lift = -0.5
	await _steps(72)
	controls.lift = 0.0
	controls.brake = false
	controls.drive = -0.32
	await _drive_until(func() -> bool: return truck.position.z < 10.1, 740)
	controls.drive = 0.0
	controls.brake = true
	await _steps(35)
	_expect(Delivery.is_ready(load, mast, CONTRACT.drops[0], Contracts.TRAILER_BAY_HALF),
		"Loaded crossing and set-down at T1 (%s, truck %s)" % [load.position, truck.position])
	await _steps(32)
	_expect(_game.shift.delivered == 0 and _game.shift.next_stamp() == 0, "Set-down alone does not earn pay")
	_expect(not _game._can_stamp(), "Check-in is hidden outside the parking box")
	for index: int in CONTRACT.drops.size():
		if index > 0:
			Delivery.reset_body(_game.shift.loads[index], CONTRACT.drops[index], false)
		if index == 0 and profile == Truck.STAND_UP:
			controls.brake = false
			controls.drive = -0.38
			await _drive_until(func() -> bool: return truck.position.z < 5.95, 370)
			controls.drive = -0.18
			controls.steer = 1.0
			await _drive_until(func() -> bool: return truck.global_basis.z.z > 0.998, 1550)
			controls.steer = 0.0
			await _drive_until(func() -> bool: return truck.position.z > 8.14, 620)
		else:
			Delivery.reset_body(truck, Vector3(-7.08, 0.38, 8.45), false)
		controls.drive = 0.0
		controls.brake = true
		controls.parking_brake = false
		await _steps(60)
		_expect(not _game._can_stamp(), "Service brake cannot replace the parking brake at the desk")
		controls.parking_brake = true
		await _steps(3)
		_expect(_game.hud._dock_stamp.visible and _game._can_stamp(), "Parked truck can stamp staged freight at %s (heading %s)" % [truck.position, truck.global_basis.z])
		_game.hud._dock_stamp.pressed.emit()
		_expect(not controls.driving_enabled and _game.camera_rig.operator_off_truck and _game._operator.get_parent() == _game,
			"Operator gets off and the truck stays parked")
		if index == 1 and profile == Truck.STAND_UP:
			var displaced := _game.shift.loads[index]
			Delivery.reset_body(displaced, CONTRACT.drops[index] + Vector3.RIGHT, false)
			await _steps(8)
			_expect(_game.shift.delivered == index and controls.driving_enabled and _game._dock_stamp < 0,
				"Moving the pallet during check-in cancels its stamp")
			Delivery.reset_body(displaced, CONTRACT.drops[index], false)
			await _steps(50)
			_game.hud._dock_stamp.pressed.emit()
		await _steps(180)
		if profile != Truck.STAND_UP:
			_expect(not controls.driving_enabled, "The seated truck needs longer to check in")
			await _steps(220)
		_expect(_game.shift.delivered == index + 1 and _game._dock_stamp == -1 and not _game.camera_rig.operator_off_truck,
			"One stamp accepts one load and returns the operator to the truck")
	_expect(_game.phase == Dispatch.Phase.FINISHED, "All three stamped pallets finish the shift")
	var receipt := Career.new(_game.career_path).pending_invoice()
	_expect(receipt.get("delivered") == 3 and receipt.get("turn_credit", 0) == (30 if profile == Truck.STAND_UP else 0),
		"Clean check-ins persist with the correct truck credit")
	root.remove_child(_game)
	_game.free()
	DirAccess.remove_absolute(prefix + "-options.cfg")
	DirAccess.remove_absolute(prefix + "-career.cfg")
	await process_frame


func _drive_until(reached: Callable, frames: int) -> void:
	for frame: int in frames:
		if reached.call() or _game.phase != Dispatch.Phase.RUNNING:
			break
		await physics_frame


func _steps(count: int) -> void:
	for frame: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
