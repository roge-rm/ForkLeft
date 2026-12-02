extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Contracts := preload("res://scripts/contracts.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Fixture := preload("res://tests/authored_shift_fixture.gd")
const Truck := preload("res://scripts/truck.gd")
const Clips := preload("res://scripts/work_audio_clips.gd")
const Bank := preload("res://audio/worksite.res")

var _game: Dispatch
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Main.instantiate()
	_game.options_path = "user://pneumatic-work-%d.cfg" % Time.get_ticks_usec()
	_game.career_path = _game.options_path + ".career"
	if Fixture.write(_game.career_path, {"day": Contracts.PNEUMATIC_DAY, "cash": 0, "accepted": "",
			"receipts": [], "invoice_pending": false}, [Contracts.ROUGH_TRANSFER.id, Contracts.YARD.id]) != OK:
		push_error("Could not create the authored worksite fixture.")
		_game.free()
		quit(1)
		return
	root.add_child(_game)
	_game._pick_contract(Contracts.ROUGH_TRANSFER.id)
	_game._reset_job(_game.job_index, true)
	var truck := _game.truck as Truck
	truck.apply_profile(Truck.PNEUMATIC)
	var controls = _game.controls
	var load := _game.shift.loads[0]
	var pickup: Vector3 = Contracts.ROUGH_TRANSFER.pickups[0]
	var drop: Vector3 = Contracts.ROUGH_TRANSFER.drops[0]
	var deck := _game.yard.get_node("RaisedTransferApron")
	_expect(deck.visible and deck.get_node("WetRamp").get_meta("wet_paving"),
		"Juniper's transfer shift opens the wet ramp and raised deck")
	_expect(Bank.clip(Clips.Sound.DIESEL_IDLE).loop_mode == AudioStreamWAV.LOOP_FORWARD
		and Bank.clip(Clips.Sound.DIESEL_POWER).loop_mode == AudioStreamWAV.LOOP_FORWARD,
		"Diesel has its own continuous engine loops")
	controls.brake = true
	await _steps(60)
	_expect(truck.grounded and absf(truck.position.y - Truck.PNEUMATIC_RIDE_HEIGHT) < 0.06,
		"Diesel settles at its pneumatic ride height (%s)" % truck.position)

	controls.brake = false
	controls.drive = 0.17
	for frame: int in 220:
		if truck.position.z < pickup.z + 1.57:
			break
		await physics_frame
	controls.drive = 0.0
	controls.brake = true
	await _steps(18)
	controls.lift = 0.35
	for frame: int in 145:
		if load.position.y > 0.12:
			break
		await physics_frame
	controls.lift = 0.0
	controls.tilt = 0.35
	await _steps(32)
	controls.lift = 0.0
	controls.tilt = 0.0
	await _steps(8)
	_expect(load.tine_truck == truck and load.position.y > 0.11 and not load.cargo_damaged,
		"Diesel can pick up a 1,350 kg stillage from the actual floor (%s, %s)" % [load.position, truck.position])

	# Put the carried load and truck on the south side of the crossing facing up the ramp.
	var turn := Basis(Vector3.UP, PI)
	var local_load := truck.to_local(load.position)
	Delivery.reset_body(truck, Vector3(drop.x, Truck.PNEUMATIC_RIDE_HEIGHT, 0.9), true)
	truck.basis = turn
	Delivery.reset_body(load, truck.to_global(local_load), false)
	load.basis = turn
	truck.freeze = false
	_game.yard.crossing.reset(false)
	await _steps(28)
	controls.brake = false
	controls.drive = 0.29
	for frame: int in 420:
		if truck.position.z >= 4.65:
			break
		_align_uphill(truck, drop.x)
		await physics_frame
	controls.steer = 0.0
	controls.drive = 0.0
	controls.brake = true
	await _steps(35)
	var stopped_at := truck.position.z
	_expect(stopped_at >= 4.58 and stopped_at < 5.20 and absf(truck.linear_velocity.z) < 0.13,
		"The loaded diesel stops on the wet incline (%s)" % truck.position)
	controls.brake = false
	controls.drive = 0.34
	for frame: int in 400:
		if load.position.z >= drop.z - 0.22:
			break
		_align_uphill(truck, drop.x)
		await physics_frame
	controls.steer = 0.0
	controls.drive = 0.0
	controls.brake = true
	await _steps(25)
	_expect(truck.position.z > stopped_at + 1.5 and absf(load.position.z - drop.z) < 0.45
		and load.tine_truck == truck and not load.cargo_damaged,
		"The loaded diesel restarts and reaches the deck without a spill (%s, %s)" % [load.position, truck.position])
	controls.lift = -0.45
	controls.tilt = -0.35
	await _steps(32)
	controls.tilt = 0.0
	for frame: int in 120:
		if _game.mast.height <= _game.mast.MIN_HEIGHT + 0.002:
			break
		await physics_frame
	controls.lift = 0.0
	await _steps(20)
	controls.brake = false
	controls.drive = -0.40
	for frame: int in 240:
		if _game.mast.pallet_is_clear(load):
			break
		await physics_frame
	controls.drive = 0.0
	controls.brake = true
	await _steps(75)
	_expect(_game.shift.delivered == 1,
		"The first stillage settles on the deck (%s), clear %s, tip %s, height %.3f, tilt %.3f, upright %.3f, tipped %s" % [
			load.position, _game.mast.pallet_is_clear(load), _game.mast.tine_tips()[0], _game.mast.height,
			_game.mast.tilt, load.basis.y.y, truck.is_tipped()])

	_game._pick_contract(Contracts.YARD.id)
	_game._reset_job(_game.job_index, false)
	await _steps(2)
	_expect(not deck.visible and deck.get_node("WetRamp").collision_layer == 0,
		"Returning to ordinary Juniper work removes the raised apron from the driving surface")
	truck.apply_profile(Truck.COUNTERBALANCE)
	var front := truck.get_node("Wheels/FrontLeft/Tire")
	_expect(not front.get_node("PneumaticTire").visible and front.get_child(0).visible,
		"Switching back restores the standard Counterbalance tires")
	DirAccess.remove_absolute(_game.options_path)
	DirAccess.remove_absolute(_game.career_path)
	if _failures == 0:
		print("Pneumatic work passed: pickup, brake and restart on the wet ramp, deck delivery and site reset.")
	quit(mini(_failures, 1))


func _align_uphill(truck: Truck, target_x: float) -> void:
	var offset := truck.position.x - target_x
	var heading := -truck.global_basis.z.x
	_game.controls.steer = clampf(offset * 0.38 + heading * 1.25, -0.28, 0.28)


func _steps(count: int) -> void:
	for frame: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
