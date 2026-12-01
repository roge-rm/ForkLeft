extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Contracts := preload("res://scripts/contracts.gd")
const Career := preload("res://scripts/career.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Truck := preload("res://scripts/truck.gd")

var _game: Dispatch
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_expect(Contracts.GLASS_STOCK.id in Contracts.offers_for(12)
		and Contracts.TRANSFER_STANDS.id in Contracts.offers_for(18)
		and Contracts.HIGH_BAY.id in Contracts.offers_for(14)
		and Contracts.ROUGH_TRANSFER.id in Contracts.offers_for(15),
		"The later rota keeps the glass, stands, high-bay and wet apron jobs")
	await _shift(Contracts.TIMBER_SORT, Truck.ROUGH_NIMBLE, Contracts.TIMBER_NIMBLE_DAY, Career.TIMBER_NIMBLE_PRICE)
	await _shift(Contracts.TIMBER_HAUL, Truck.ROUGH_HEAVY, Contracts.TIMBER_HEAVY_DAY, Career.TIMBER_HEAVY_PRICE)
	if _failures == 0:
		print("Timber work passed: dealer, booking, physical pickup, unpaved haul and set-down for both trucks.")
	quit(mini(_failures, 1))


func _shift(contract: Dictionary, profile: int, day: int, price: int) -> void:
	_game = Main.instantiate()
	var stamp := str(Time.get_ticks_usec())
	_game.options_path = "user://timber-options-%s.cfg" % stamp
	_game.career_path = "user://timber-career-%s.cfg" % stamp
	var save := ConfigFile.new()
	# This save uses the offer list from before the timber yard opened.
	save.set_value("career", "state", {"day": day, "cash": 6000, "offers": ["morning_receiving", "line_changeover"],
		"accepted": "", "receipts": [], "invoice_pending": false})
	save.save(_game.career_path)
	root.add_child(_game)
	_expect(contract.id not in Contracts.offers_for(day - 1) and contract.id in _game.career.offers(),
		"An older open save gains %s on day %d" % [contract.name, day])
	_game.select_contract(contract.id)
	await _steps(2)
	_expect(_game.hud._action.disabled and not Contracts.equipment_requirement(contract, Truck.PNEUMATIC).is_empty(),
		"The board requires the site truck for %s" % contract.name)
	_game._buy_career_truck(profile, false)
	await _steps(2)
	_expect(_game.career.cash() == 6000 - price and _game.truck.profile_index == profile and _game.career.owns(Truck.STARTER),
		"The dealer buys the truck and keeps the previous one")
	_game.start_or_restart()
	await _steps(3)
	var career := Career.new(_game.career_path)
	_expect(career.error == OK and career.accepted() == contract.id and career.truck() == profile,
		"The booking and truck persist")
	var truck := _game.truck as Truck
	var controls = _game.controls
	var load := _game.shift.loads[0]
	var pickup: Vector3 = contract.pickups[0]
	var bay: Vector3 = contract.drops[0]
	var yard := _game.timber_yard
	_expect(yard.visible and not _game.warehouse.visible and _game.yard == null,
		"Willow Timber opens as a separate site")
	_expect(load.timber_bundle == (profile == Truck.ROUGH_NIMBLE),
		"The two contracts use different freight")
	var gravel: StaticBody3D = yard.get_node("Gravel")
	var mud: StaticBody3D = yard.get_node("Mud")
	_expect(gravel.get_meta("ground") == &"gravel" and mud.get_meta("ground") == &"mud",
		"Both surfaces have physical colliders with distinct traction")
	_expect(truck._ground_grip(mud, Truck.PROFILES[profile]) > truck._ground_grip(mud, Truck.PROFILES[Truck.PNEUMATIC])
		and Truck.PROFILES[Truck.ROUGH_NIMBLE].mud_grip > Truck.PROFILES[Truck.ROUGH_HEAVY].mud_grip,
		"The nimble truck has the most mud grip")
	controls.brake = true
	await _steps(55)
	_expect(truck.grounded and absf(truck.position.y - Truck.PROFILES[profile].ride_height) < 0.08,
		"The truck settles at its intended ride height (%s)" % truck.position)
	controls.brake = false
	controls.drive = 0.14
	var heel_z: float = Truck.PROFILES[profile].mast_z
	for frame: int in 325:
		if truck.position.z < pickup.z - heel_z + 0.36:
			break
		await physics_frame
	controls.drive = 0.0
	controls.brake = true
	await _steps(20)
	controls.lift = 0.35
	await _steps(100)
	controls.lift = 0.0
	controls.tilt = 0.3
	await _steps(22)
	controls.tilt = 0.0
	await _steps(16)
	_expect(load.tine_truck == truck and load.position.y > 0.15 and not load.cargo_damaged,
		"%s picks up its load (%s, truck %s)" % [contract.name, load.position, truck.position])

	controls.brake = false
	controls.drive = -0.42
	for frame: int in 1000:
		if truck.position.z >= -2.9 or _game.phase != Dispatch.Phase.RUNNING:
			break
		_align(truck, bay.x)
		await physics_frame
	controls.steer = 0.0
	controls.drive = 0.0
	controls.brake = true
	await _steps(32)
	var stopped_at := truck.position.z
	_expect(stopped_at > -3.1 and stopped_at < -2.4 and absf(truck.linear_velocity.z) < 0.13,
		"The loaded truck can hold on the unpaved approach (%s)" % truck.position)
	controls.brake = false
	controls.drive = -0.45
	for frame: int in 1800:
		if load.position.z >= bay.z - 0.15 or _game.phase != Dispatch.Phase.RUNNING:
			break
		_align(truck, bay.x)
		await physics_frame
	controls.steer = 0.0
	controls.drive = 0.0
	controls.brake = true
	await _steps(28)
	_expect(absf(load.position.z - bay.z) < 0.50 and absf(load.position.x - bay.x) < 0.60
		and load.tine_truck == truck and not load.cargo_damaged,
		"The load reaches the bay over uneven ground (%s, truck %s)" % [load.position, truck.position])
	controls.lift = -0.43
	controls.tilt = -0.30
	await _steps(21)
	controls.tilt = 0.0
	await _steps(80)
	controls.lift = 0.0
	controls.brake = false
	controls.drive = -0.22
	for frame: int in 160:
		if _game.mast.pallet_is_clear(load):
			break
		await physics_frame
	controls.drive = 0.0
	controls.brake = true
	await _steps(65)
	_expect(_game.shift.delivered == 1, "The load settles in the bay (%s, clear %s, velocity %s, truck %s)" % [
		load.position, _game.mast.pallet_is_clear(load), load.linear_velocity, truck.position])
	_game._pick_contract(Contracts.RECEIVING.id)
	_game._reset_job(_game.job_index, false)
	_expect(not yard.visible and _game.warehouse.visible, "Returning to Cedar hides the timber yard")
	_expect(is_equal_approx(truck.position.y, Truck.PROFILES[profile].ride_height),
		"The rough-terrain truck also starts at its ride height on a level indoor job")
	_game.queue_free()
	await process_frame
	DirAccess.remove_absolute("user://timber-options-%s.cfg" % stamp)
	DirAccess.remove_absolute("user://timber-career-%s.cfg" % stamp)


func _align(truck: Truck, lane_x: float) -> void:
	_game.controls.steer = clampf(-(truck.position.x - lane_x) * 0.52 - truck.basis.z.x * 1.5, -0.32, 0.32)


func _steps(count: int) -> void:
	for frame: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
