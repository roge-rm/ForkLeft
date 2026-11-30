extends SceneTree

const MAIN := preload("res://scenes/main.tscn")

var _fixture: Node3D
var _truck: RigidBody3D
var _pallet: RigidBody3D
var _mast
var _controls
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(800, 450)
	await _pickup_and_delivery(false)
	await _pickup_and_delivery(true)
	await _stationary_tip()
	await _high_load_loss(false)
	await _high_load_loss(true)
	if _failures == 0:
		print("Load handling passed: pickup, steady transport, repeated pickup, overload tipping and dynamic load loss.")
	quit(mini(_failures, 1))


func _pickup_and_delivery(raised: bool) -> void:
	await _setup()
	if raised:
		var world = _fixture.get_node("World")
		world.box(world, "PickupStand", Vector3(0, 0.45, 0.13), Vector3(1.16, 0.90, 0.94), Color.WHITE)
		_pallet.position.y = 0.91
		await _lift(1.0, 72)
	await _insert()
	var support_height := 0.9 if raised else 0.0
	await _lift(1.0, 55 if raised else 37)
	await _steps(50)
	_expect(_pallet.position.y > support_height + 0.13, "Pallet clears pickup support")
	_expect(_mast.fork_contacts(_pallet), "Pallet rests on the physical tines")
	var held := _pallet.position
	await _steps(22)
	_expect(_pallet.position.distance_to(held) < 0.035, "Braked truck holds a stationary load")
	await _drive(-0.7, 71)
	_expect(_pallet.position.z > held.z + 0.95, "Pallet moves with truck under load")
	_expect(_truck.global_basis.y.y > 0.95, "Truck stays upright during transport")
	await _lift(-1.0, 160 if raised else 55)
	await _steps(40)
	_expect(absf(_pallet.position.y) < 0.025, "Pallet rests on the delivery floor")
	_expect(not _mast.pallet_is_clear(_pallet), "Tines still occupy the pallet slots")
	await _drive(-0.5, 90)
	_expect(_mast.pallet_is_clear(_pallet), "Withdrawing the tines clears the pallet")
	await _insert()
	await _lift(1.0, 44)
	await _steps(60)
	_expect(_pallet.position.y > 0.13 and _mast.fork_contacts(_pallet), "Same pallet can be picked up again")


func _stationary_tip() -> void:
	await _setup()
	_pallet.mass = 1700.0
	await _insert()
	_controls.tilt = 1.0
	_controls.lift = 1.0
	await _steps(34)
	_controls.tilt = 0.0
	await _steps(155)
	_controls.lift = 0.0
	await _steps(120)
	_expect(_truck.global_basis.y.y > 0.96, "Back tilt keeps the high load upright")
	var relative_z := _truck.to_local(_pallet.position).z
	_controls.tilt = -1.0
	await _steps(49)
	_controls.tilt = 0.0
	await _steps(120)
	_expect(_truck.to_local(_pallet.position).z < relative_z - 0.45, "Forward load shifts away from the truck")
	_expect(_truck.global_basis.y.y < 0.8, "Forward overload can tip a stationary truck")


func _high_load_loss(steer_and_reverse: bool) -> void:
	await _setup()
	await _insert()
	await _lift(1.0, 192)
	await _steps(65)
	_expect(is_equal_approx(_mast.height, _mast.max_height) and _mast.fork_contacts(_pallet),
		"Forks can carry the pallet at full raise")
	_controls.brake = false
	_controls.drive = 0.68 if steer_and_reverse else 1.0
	await _steps(73 if steer_and_reverse else 71)
	_expect(_truck.linear_velocity.length() > (2.3 if steer_and_reverse else 3.0) and _mast.fork_contacts(_pallet),
		"Truck reaches speed with the load still on its forks")
	var reverse := InputEventScreenTouch.new()
	var start := _truck.to_local(_pallet.position)
	var high := _pallet.position.y
	if steer_and_reverse:
		var pedal: Rect2 = _controls._regions.drive
		reverse.position = pedal.position + pedal.size * Vector2(0.5, 0.75)
		reverse.pressed = true
		_controls._input(reverse)
		_controls.steer = 0.45
		_expect(_controls.brake_amount > 0.7 and _controls.drive == 0.0,
			"Touching reverse while travelling forward applies the brake")
	else:
		_controls.drive = 0.0
		_controls.brake = true
	var slide := false
	var least_upright := 1.0
	for frame: int in 85:
		await _steps(1)
		if steer_and_reverse and frame == 18:
			_controls.steer = 0.0
		least_upright = minf(least_upright, _truck.global_basis.y.y)
		if _mast.fork_contacts(_pallet):
			var offset := _truck.to_local(_pallet.position) - start
			slide = slide or offset.z < -0.25
	var dropped: bool = _mast.pallet_is_clear(_pallet) and _pallet.position.y < high - 0.8
	if steer_and_reverse:
		reverse.pressed = false
		_controls._input(reverse)
		_expect(dropped or least_upright < 0.90,
			"Steering while braking into reverse can drop a raised load or tip the truck")
	else:
		_expect(slide and dropped, "Hard braking slides the raised load off the forks")
		_expect(least_upright > 0.90, "A load can come free while the truck stays upright")


func _setup() -> void:
	if is_instance_valid(_fixture):
		_fixture.queue_free()
		await process_frame
	_fixture = MAIN.instantiate()
	_fixture.set_script(null)
	root.add_child(_fixture)
	_truck = _fixture.get_node("Truck")
	_pallet = _fixture.get_node("PracticePallet")
	_mast = _truck.get_node("MastMount")
	_controls = _fixture.get_node("DriveInput")
	_controls.sound_enabled = false
	await _steps(110)


func _insert() -> void:
	_controls.brake = false
	_controls.drive = 0.26
	for i: int in 340:
		if _truck.position.z <= _pallet.position.z + 1.67:
			break
		await _steps(1)
	_controls.drive = 0.0
	_controls.brake = true
	await _steps(36)
	_expect(not _mast.pallet_is_clear(_pallet), "Positioned the tines in the pallet slots")


func _lift(direction: float, count: int) -> void:
	_controls.lift = direction
	await _steps(count)
	_controls.lift = 0.0


func _drive(direction: float, count: int) -> void:
	_controls.brake = false
	_controls.drive = direction
	await _steps(count)
	_controls.drive = 0.0
	_controls.brake = true
	await _steps(36)


func _steps(count: int) -> void:
	for i: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
