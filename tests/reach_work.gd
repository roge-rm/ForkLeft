extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const Contracts := preload("res://scripts/contracts.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Truck := preload("res://scripts/truck.gd")
const Operator := preload("res://art/kit/operator_art.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Fixture := preload("res://tests/authored_shift_fixture.gd")

var _game: Dispatch
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = MAIN.instantiate()
	_game.options_path = "user://reach-work-%d.cfg" % Time.get_ticks_usec()
	_game.career_path = _game.options_path + ".career"
	if Fixture.write(_game.career_path, {"day": Contracts.REACH_DAY, "cash": 0, "accepted": "",
			"receipts": [], "invoice_pending": false}, [Contracts.HIGH_BAY.id, Contracts.RECEIVING.id]) != OK:
		push_error("Could not create the authored worksite fixture.")
		_game.free()
		quit(1)
		return
	root.add_child(_game)
	_game._pick_contract(Contracts.HIGH_BAY.id)
	_game._reset_job(_game.job_index, true)
	_game.truck.apply_profile(Truck.REACH)
	await _steps(65)
	_expect(_game.truck.grounded and _game.truck.global_basis.y.y > 0.98
		and absf(_game.truck.position.y - 0.437) < 0.08, "All four Reach wheels support the truck")
	_expect(_game.warehouse.has_node("HighBay") and not _game.warehouse.has_node("JobMarkers/PalletStand"),
		"High-bay freight uses the rack deck instead of a freestanding stand")
	_check_standing_cab()
	for lane: int in 2:
		await _pick(lane)
		if _game.shift.loads[lane].tine_truck != _game.truck:
			break
		if lane == 0:
			await _deliver_first()
	_game._pick_contract(Contracts.RECEIVING.id)
	_game._reset_job(_game.job_index, false)
	await _steps(2)
	_expect(_game.mast.reach_limit == 0.0 and _game.mast.reach_extension == 0.0
		and not _game.warehouse.has_node("HighBay"), "Returning to the Mini clears Reach and restores receiving")
	DirAccess.remove_absolute(_game.options_path)
	DirAccess.remove_absolute(_game.career_path)
	if _failures == 0:
		print("Reach work passed: rear traction, both high-bay pickups, physical delivery and reset.")
	quit(mini(_failures, 1))


func _check_standing_cab() -> void:
	var truck := _game.truck
	var guard := truck.get_node("OverheadGuard") as CollisionShape3D
	var roof := guard.shape as BoxShape3D
	_expect(guard.position.is_equal_approx(Vector3(0, 1.72, 0.49))
		and roof.size.is_equal_approx(Vector3(1.07, 0.07, 0.99)), "The guard collision matches the standing cab roof")
	var rig = _game.camera_rig
	var operator := truck.get_node("TruckArt/Operator") as Operator
	var profile := Operator.read_profile(ConfigFile.new())
	rig.set_cab_view(true)
	for body: int in 2:
		profile.body = body
		operator.dress(profile)
		rig._process(0.0)
		var eye := Vector3(-0.22, 1.18 if body == 0 else 1.13, 0.70)
		_expect(truck.to_local(rig.camera.global_position).is_equal_approx(eye), "Reach camera uses the standing eye position")
		_expect(_game.controls.fork_cues.size() == 2, "Reach cab shows both lowered fork cues")
		_game.controls.looking_back = true
		rig._process(0.0)
		_expect(truck.to_local(rig.camera.global_position).is_equal_approx(eye)
			and rig.camera.global_basis.z.dot(truck.global_basis.z) < -0.9, "Rear view uses the same eye and looks back")
		_game.controls.looking_back = false
	rig.set_cab_view(false)

func _pick(lane: int) -> void:
	var pickup: Vector3 = Contracts.HIGH_BAY.pickups[lane]
	var load := _game.shift.loads[lane]
	var mast = _game.mast
	var controls = _game.controls
	Delivery.reset_body(_game.truck, Vector3(pickup.x, 0.437, -10.95), false)
	mast.reset()
	controls.brake = true
	await _steps(22)
	_expect(absf(load.position.y - pickup.y) < 0.025 and not load.cargo_damaged,
		"Load %d rests on its deck" % (lane + 1))
	controls.lift = 1.0
	for frame: int in 300:
		if mast.tine_tips()[0].y >= pickup.y + 0.069:
			break
		await physics_frame
	controls.lift = 0.0
	controls.brake = false
	controls.drive = 0.25
	await _steps(150)
	controls.brake = true
	controls.drive = 0.0
	await _steps(18)
	var stopped_at: float = _game.truck.position.z
	var tips: PackedVector3Array = mast.tine_tips()
	_expect(stopped_at < -11.8 and stopped_at > -12.2 and tips[0].z > load.position.z + 0.10,
		"The stop leaves retracted forks short of a safe insertion (truck %.3f, tip %.3f)" % [stopped_at, tips[0].z])
	controls.reach = 1.0
	await _steps(127)
	controls.reach = 0.0
	_expect(mast.reach_extension > 0.67 and mast.tine_tips()[0].z < load.position.z - 0.20,
		"Extended forks reach beneath the pallet")
	controls.lift = 0.48
	await _steps(56)
	controls.lift = 0.0
	await _steps(12)
	_expect(load.tine_truck == _game.truck and load.position.y > pickup.y + 0.10 and not load.cargo_damaged,
		"Physical lift clears deck %d (load %s, tip %s)" % [lane + 1, load.position, mast.tine_tips()[0]])
	controls.reach = -1.0
	await _steps(127)
	controls.reach = 0.0
	controls.brake = false
	controls.drive = -0.35
	for frame: int in 220:
		if _game.truck.position.z >= -10.35:
			break
		await physics_frame
	controls.drive = 0.0
	controls.brake = true
	await _steps(24)
	_expect(load.tine_truck == _game.truck and load.position.z > pickup.z + 1.8 and mast.reach_extension < 0.025,
		"Reach retracts with freight and backs clear of deck %d" % (lane + 1))


func _deliver_first() -> void:
	var controls = _game.controls
	var load := _game.shift.loads[0]
	controls.lift = -0.52
	for frame: int in 460:
		if load.position.y < 0.32:
			break
		await physics_frame
	controls.lift = 0.0
	controls.tilt = 0.25
	await _steps(35)
	controls.tilt = 0.0
	var goal: Vector3 = Contracts.HIGH_BAY.drops[0]
	controls.brake = false
	controls.drive = -0.44
	for frame: int in 1800:
		if load.position.z >= goal.z + 0.47:
			break
		var lane_x: float = Contracts.HIGH_BAY.pickups[0].x
		var error: float = lane_x - _game.truck.position.x
		controls.steer = clampf(error * 0.55 - _game.truck.rotation.y * 1.3, -0.28, 0.28)
		await physics_frame
	controls.steer = 0.0
	controls.drive = 0.0
	controls.brake = true
	await _steps(28)
	_expect(absf(load.position.z - goal.z - 0.55) < 0.38 and not load.cargo_damaged,
		"Retracted freight travels to the outbound floor bay (load %s, truck %s)" %
		[load.position, _game.truck.position])
	controls.tilt = -0.25
	await _steps(32)
	controls.tilt = 0.0
	controls.reach = 1.0
	await _steps(127)
	controls.reach = 0.0
	controls.lift = -0.45
	await _steps(115)
	controls.lift = 0.0
	controls.brake = false
	controls.drive = -0.36
	for frame: int in 165:
		if _game.mast.pallet_is_clear(load):
			break
		await physics_frame
	controls.drive = 0.0
	controls.brake = true
	controls.reach = -1.0
	await _steps(127)
	controls.reach = 0.0
	await _steps(32)
	_expect(_game.shift.delivered == 1, "Floor delivery did not settle (pallet %s, truck %s, forks %s, tip %s)" %
		[load.position, _game.truck.position, _game.mast.height, _game.mast.tine_tips()[0]])


func _steps(count: int) -> void:
	for frame: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
