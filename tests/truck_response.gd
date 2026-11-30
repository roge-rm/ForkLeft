extends SceneTree

const Truck := preload("res://scripts/truck.gd")
const TruckScene := preload("res://scenes/truck.tscn")
const PalletScene := preload("res://scenes/pallet.tscn")
const TURN_STEPS := 15
const BRAKE_STEPS := 18

class Controls extends Node3D:
	var steer := 0.0
	var drive := 0.0
	var brake_amount := 0.0
	var lift := 0.0
	var tilt := 0.0


var _fixture: Node3D
var _truck: Truck
var _controls: Controls
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var shallow_turn: float = await _turn(0.30)
	var full_turn: float = await _turn(1.0)
	_expect(shallow_turn > 0.04 and full_turn > shallow_turn * 2.0,
		"Full stick changes direction faster than a small correction")
	_expect(full_turn > 0.12, "Full stick yaws the moving truck by at least 0.12 rad in 0.25 seconds")
	_controls.steer = -1.0
	await _steps(10)
	_expect(_truck.rear_angle < -0.40, "The steering axle changes direction within 0.17 seconds")

	var coast: float = await _speed_after_braking(0.0)
	await _steps(60 - BRAKE_STEPS)
	var coast_after_second := _truck.linear_velocity.dot(Vector3.FORWARD)
	_expect(coast > 1.0 and coast < 1.8 and coast_after_second < 0.7,
		"Releasing the throttle leaves a short roll that slows within a second")
	var light: float = await _speed_after_braking(0.20)
	var full: float = await _speed_after_braking(1.0)
	_expect(coast > light + 0.25 and light > full + 0.25,
		"Partial brake slows the truck more than coasting and less than full brake")
	var lpg: Vector2 = await _release_distance(0)
	var electric: Vector2 = await _release_distance(1)
	var loaded: Vector2 = await _loaded_release()
	_expect(lpg.x >= 0.7 and lpg.x <= 1.15 and lpg.y < 1.5,
		"Counterbalance rolls about a metre from 2.2 m/s")
	_expect(electric.x < lpg.x and electric.y < lpg.y, "Compact has a shorter release")
	_expect(loaded.x > lpg.x and loaded.x < 1.45 and loaded.y < 1.90,
		"800 kg of freight extends the roll without a long low-speed tail")
	_expect(absf(await _speed_after_braking(0.0, 0.02) - coast) < 0.10,
		"Easing toward centre blends into release braking")
	await _check_creep_and_swing()
	await _check_crawl_turns()
	await _check_rear_axle()
	await _check_cross_slope_braking()
	print("Truck response: yaw after 0.25 s %.3f/%.3f rad, speed after 0.30 s %.2f/%.2f/%.2f m/s"
		% [shallow_turn, full_turn, coast, light, full])
	print("Coasting speed after 1 s: %.2f m/s" % coast_after_second)
	print("Release from 2.2 m/s: Counterbalance %.2f m in %.2f s, Compact %.2f m in %.2f s" %
		[lpg.x, lpg.y, electric.x, electric.y])
	print("Release with an 800 kg pallet: %.2f m in %.2f s" % [loaded.x, loaded.y])
	quit(mini(_failures, 1))


func _turn(input: float) -> float:
	await _roll_straight()
	_controls.steer = input
	await _steps(TURN_STEPS)
	return absf(_truck.rotation.y)


func _speed_after_braking(amount: float, pedal := 0.0) -> float:
	await _roll_straight()
	_controls.drive = pedal
	_controls.brake_amount = amount
	await _steps(BRAKE_STEPS)
	return _truck.linear_velocity.dot(Vector3.FORWARD)


func _release_distance(profile: int) -> Vector2:
	await _setup(profile)
	_truck.linear_velocity = Vector3.FORWARD * 2.2
	return await _measure_release()


func _loaded_release() -> Vector2:
	await _setup()
	var load = PalletScene.instantiate()
	load.mass = 800.0
	load.position = Vector3(0, 0.01, _truck.position.z - 1.56)
	_fixture.add_child(load)
	_controls.brake_amount = 1.0
	await _steps(25)
	_controls.lift = 1.0
	await _steps(22)
	_controls.lift = 0.0
	_controls.tilt = 1.0
	await _steps(15)
	_controls.tilt = 0.0
	await _steps(35)
	_controls.brake_amount = 0.0
	_controls.drive = 0.50
	await _steps(200)
	_expect(load.tine_truck == _truck and _truck.linear_velocity.z < -2.10,
		"Truck reaches test speed with a low 800 kg pallet on its forks")
	var stop := await _measure_release()
	_expect(load.tine_truck == _truck, "Normal release leaves a low back-tilted load on the forks")
	return stop


func _measure_release() -> Vector2:
	_controls.drive = 0.0
	var start := _truck.position.z
	for frame in range(1, 121):
		await physics_frame
		if absf(_truck.linear_velocity.z) < 0.10:
			return Vector2(start - _truck.position.z, frame / 60.0)
	return Vector2(INF, INF)


func _check_creep_and_swing() -> void:
	await _setup()
	_controls.drive = 0.15
	await _steps(120)
	var creep := _truck.linear_velocity.dot(Vector3.FORWARD)
	_expect(creep > 0.30 and creep < 0.50, "Light pedal produces a steady forward creep")
	_controls.steer = 1.0
	var tail_local := Vector3(-0.52, 0.0, 0.99)
	var front_local := Vector3(-0.52, 0.0, -0.74)
	var tail_start := _truck.to_global(tail_local).x
	var front_start := _truck.to_global(front_local).x
	await _steps(90)
	var tail_swing := tail_start - _truck.to_global(tail_local).x
	var front_swing := front_start - _truck.to_global(front_local).x
	_expect(tail_swing > 0.15 and tail_swing > front_swing + 0.20,
		"Rear corner sweeps out as the forks turn into a tight aisle (tail %.2f m, front %.2f m)" %
			[tail_swing, front_swing])


func _check_crawl_turns() -> void:
	for profile in 2:
		for drive_input: float in [0.15, -0.15]:
			for steer_input: float in [-1.0, 1.0]:
				await _setup(profile)
				_controls.drive = drive_input
				await _steps(105)
				var straight := absf(_truck.linear_velocity.dot(_truck.global_basis.z))
				_controls.steer = steer_input
				await _steps(150)
				var turning := absf(_truck.linear_velocity.dot(_truck.global_basis.z))
				var turn := -_truck.rotation.y * signf(steer_input * drive_input)
				_expect(turning >= straight * 0.90 and turn > (0.40 if drive_input > 0.0 else 0.23),
					"Crawl turn uses both steer directions while keeping its pace (truck %d, input %.2f/%.1f, %.3f to %.3f m/s, %.1f°)" %
						[profile, drive_input, steer_input, straight, turning, rad_to_deg(turn)])
				if steer_input > 0.0:
					print("Crawl turn truck %d at %.2f: %.3f to %.3f m/s, %.1f°"
						% [profile, drive_input, straight, turning, rad_to_deg(turn)])


func _check_rear_axle() -> void:
	await _setup()
	_floor_box(Vector3(0.57, 0.05, 5.75), Vector3(0.5, 0.1, 0.65))
	await _steps(85)
	var raised_roll := _truck.rear_axle_roll
	_expect(raised_roll > 0.065 and absf(_truck.rotation.z) < 0.025,
		"One rear tire can ride up 10 cm while the chassis stays level")

	await _setup(0, false)
	_floor_box(Vector3(0, -0.15, -15), Vector3(50, 0.3, 40))
	_floor_box(Vector3(-10, -0.15, 15), Vector3(20, 0.3, 20))
	var peak_axle := 0.0
	var peak_body := 0.0
	for frame in 90:
		await physics_frame
		peak_axle = maxf(peak_axle, absf(_truck.rear_axle_roll))
		peak_body = maxf(peak_body, absf(_truck.rotation.z))
	_expect(is_equal_approx(peak_axle, Truck.REAR_AXLE_TRAVEL) and peak_body > 0.025,
		"Dropping a rear wheel off an edge reaches the axle stop and rolls the chassis")
	print("Rear axle: 10 cm step %.1f°, edge %.1f°, chassis at edge %.1f°" %
		[rad_to_deg(raised_roll), rad_to_deg(peak_axle), rad_to_deg(peak_body)])


func _roll_straight() -> void:
	await _setup()
	_controls.drive = 0.55
	await _steps(95)
	_expect(_truck.linear_velocity.dot(Vector3.FORWARD) > 2.0,
		"The truck builds speed through its normal drive input")


func _check_cross_slope_braking() -> void:
	await _setup(0, false)
	var slab := _floor_box(Vector3(0, -0.15, 5), Vector3(40, 0.3, 40))
	slab.rotation.z = 0.12
	_controls.brake_amount = 1.0
	await _steps(90)
	var held := _truck.position.x
	await _steps(90)
	_expect(absf(_truck.position.x - held) < 0.03, "Brake grip holds on a cross-slope")
	_controls.brake_amount = 0.0
	await _steps(120)
	_expect(_truck.position.x < held - 0.12, "Releasing the brake permits downhill drift")


func _setup(profile := 0, flat_floor := true) -> void:
	if is_instance_valid(_fixture):
		_fixture.queue_free()
		await process_frame
	_fixture = Node3D.new()
	if flat_floor:
		_floor_box(Vector3(0, -0.15, 0), Vector3(80, 0.3, 80))
	_controls = Controls.new()
	_controls.name = "DriveInput"
	_fixture.add_child(_controls)
	_truck = TruckScene.instantiate()
	_fixture.add_child(_truck)
	root.add_child(_fixture)
	_truck.apply_profile(profile)
	if not flat_floor:
		return
	await _steps(45)


func _floor_box(at: Vector3, size: Vector3) -> StaticBody3D:
	var floor := StaticBody3D.new()
	floor.position = at
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	floor.add_child(collider)
	_fixture.add_child(floor)
	return floor


func _steps(count: int) -> void:
	for i: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
