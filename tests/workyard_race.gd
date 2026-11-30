extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Dispatch := preload("res://scripts/dispatch.gd")
const Rival := preload("res://scripts/rival.gd")
const Yard := preload("res://scripts/workyard.gd")
const Delivery := preload("res://scripts/delivery.gd")

var _race: Dispatch
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_race = Main.instantiate()
	_race.entry_job = 0
	_race.best_path = "user://test-yard-%d.cfg" % Time.get_ticks_usec()
	_race.options_path = _race.best_path + ".options"
	root.add_child(_race)
	_race.controls.sound_enabled = false
	var wheelbase: float = _race.truck.get_node("Wheels/FrontLeft").position.z
	var base_mass := _race.truck.mass
	var full_lift: float = _race.mast.max_height
	_race.select_job(2)
	_race.select_truck(1)
	await _steps(3)
	_expect(_race.truck.profile_index == 1 and _race.truck.mass < base_mass, "Selected truck is lighter")
	_expect(_race.truck.get_node("Wheels/FrontLeft").position.z > wheelbase, "Compact has a shorter wheelbase")
	_expect(_race.mast.max_height < full_lift, "Compact has a shorter lift")
	_expect(_race.truck.position.is_equal_approx(Yard.PLAYER_START) and _race.truck.freeze, "Yard has its own start")
	_expect(_race.pallet.mass == Yard.LOAD_MASS, "Yard uses the light race load")
	_expect(_race.pallet != _race.rival.pallet and Yard.PLAYER_BAY != Yard.RIVAL_BAY, "Rival has a separate load and bay")
	var traffic := _race.yard.crossing
	var traffic_start := traffic.position
	_race.start_or_restart()
	await _steps(170)
	_expect(traffic.position.x > traffic_start.x + 2.0, "Utility shuttle moves along the crossing")
	_expect(is_equal_approx(traffic.position.z, Yard.Crossing.CROSS_Z) and traffic.collision_layer == Yard.Crossing.LAYER,
		"Shuttle stays on the marked crossing and has a collision body")
	var rival := _race.rival
	var yielded := false
	for step: int in 50 * 60:
		if rival.stage == Rival.Stage.DONE or rival.stage == Rival.Stage.FAILED:
			break
		if rival.stage == Rival.Stage.CARRY and rival.brake and traffic.warning_at(rival.truck.position):
			yielded = true
		await physics_frame
	_expect(yielded, "Rival yields when its lane is blocked")
	_expect(rival.stage == Rival.Stage.DONE and rival.collected and rival.finish_time > 0.0,
		"Rival physically completed a pickup and delivery")
	_expect(Delivery.is_ready(rival.pallet, rival.mast, Yard.RIVAL_BAY), "Rival load is settled and its forks are clear")
	await _drive_player()
	_expect(_race.phase == Dispatch.Phase.FINISHED, "Compact can deliver the yard load")
	_expect(_race.hud._objective.text.begins_with("Rival wins"), "The first finisher wins")
	_race.start_or_restart()
	await _steps(3)
	_expect(_race.phase == Dispatch.Phase.RUNNING and _race.elapsed < 0.1 and rival.finish_time == 0.0
		and not rival.collected, "Restart clears both race results")
	_expect(traffic.position.distance_to(traffic_start) < 0.025, "Restart restores the traffic position")
	_expect(rival.pallet.position.distance_to(Yard.RIVAL_PICKUP) < 0.025, "Restart restores rival load")
	_race.select_job(0)
	_race.select_truck(0)
	await _steps(3)
	_expect(not _race.yard.visible and rival.truck.freeze and not traffic.is_physics_processing(),
		"Switching to warehouse stops and hides the yard race")
	_expect(_race.truck.profile_index == 0 and _race.truck.mass == base_mass and _race.mast.max_height == full_lift,
		"Counterbalance specification is restored")
	DirAccess.remove_absolute(_race.best_path)
	DirAccess.remove_absolute(_race.options_path)
	if _failures == 0:
		print("Workyard race passed: traffic, both trucks, two physical deliveries, result and restart.")
	quit(mini(_failures, 1))


func _drive_player() -> void:
	var controls = _race.controls
	var truck := _race.truck
	var pallet := _race.pallet
	for i: int in 25 * 60:
		var distance := truck.position.z - pallet.position.z
		if distance <= 1.53:
			break
		var pedal := 0.25 if distance < 3.5 else 0.58
		_move(pedal, _yielding(-1.0))
		await physics_frame
	_move(0.0, true)
	await _steps(39)
	controls.lift = 1.0
	await _steps(39)
	controls.lift = 0.0
	await _steps(25)
	_expect(_race.collected and pallet.position.y > 0.20, "Compact lifts its own pallet")
	for i: int in 30 * 60:
		if pallet.position.z >= Yard.PLAYER_BAY.z - 0.15:
			break
		_move(-0.53, _yielding(1.0))
		await physics_frame
	_move(0.0, true)
	await _steps(36)
	controls.lift = -1.0
	await _steps(50)
	controls.lift = 0.0
	_move(-0.52, false)
	await _steps(85)
	_move(0.0, true)
	await _steps(45)


func _yielding(direction: float) -> bool:
	var distance := (Yard.Crossing.CROSS_Z - _race.truck.position.z) * direction
	var edge := 1.4 if direction > 0.0 else 1.75
	return distance > edge and distance < edge + 1.40 and _race.yard.crossing.blocks(_race.truck.position.x)


func _move(pedal: float, brakes: bool) -> void:
	_race.controls.brake = brakes
	_race.controls.drive = 0.0 if brakes else pedal


func _steps(count: int) -> void:
	for i: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
