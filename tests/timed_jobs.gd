extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const Dispatch := preload("res://scripts/dispatch.gd")
const TrialGhost := preload("res://scripts/trial_ghost.gd")
const MedalArt := preload("res://scripts/medal_art.gd")
const Yard := preload("res://scripts/workyard.gd")

var _race: Dispatch
var _truck: RigidBody3D
var _pallet: RigidBody3D
var _controls
var _camera
var _failures := 0
var _trace: Array[Dictionary] = []
var _best_traces := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(800, 450)
	_race = MAIN.instantiate()
	_race.best_path = "user://test-timed-jobs-%d.cfg" % Time.get_ticks_usec()
	_race.options_path = _race.best_path + ".options"
	root.add_child(_race)
	_truck = _race.truck
	_pallet = _race.pallet
	_controls = _race.controls
	_camera = _race.get_node("CameraRig")
	physics_frame.connect(_watch)
	if "--switchback" in OS.get_cmdline_user_args():
		for profile in 2:
			await _drive_switchback(profile)
		_clean_up()
		quit(mini(_failures, 1))
		return
	if "--yard" in OS.get_cmdline_user_args():
		for profile in 2:
			await _drive_yard(profile)
		_clean_up()
		quit(mini(_failures, 1))
		return
	_expect(_race.phase == Dispatch.Phase.READY and not _controls.driving_enabled, "Job waits for Start")
	_send_pedal_touch(0.40, true)
	_expect(is_zero_approx(_controls.drive), "Throttle is held before Start")
	_send_pedal_touch(0.40, false)
	_key(KEY_ENTER, true, true)
	_key(KEY_ENTER, false)
	await _steps(3)
	_expect(_race.phase == Dispatch.Phase.READY, "A repeated Enter event does not start the clock")
	await _check_cab_view()
	for cab: bool in [false, true]:
		for index in Dispatch.JOBS.size():
			await _drive_job(index, cab)
	for profile in 2:
		await _drive_yard(profile)
	_race.hud.dispatch_pressed.emit()
	await _steps(3)
	_race.select_truck(0)
	await _check_delivery_rules()
	await _check_recovery()
	_check_medal_table()
	await _check_ghost()
	await _check_old_best_file()
	_clean_up()
	if _failures == 0:
		print("Timed jobs passed: both courses in both cameras, the yard with both trucks, keyboard shortcuts, cab cues, delivery, recovery, medals and ghost.")
	quit(mini(_failures, 1))


func _drive_job(index: int, cab: bool) -> void:
	if _race.phase != Dispatch.Phase.READY:
		_key(KEY_ESCAPE, true)
		_key(KEY_ESCAPE, false)
		await _steps(3)
	var job := Dispatch.JOBS[index]
	var raised := index == 1
	var pickup: Vector3 = job.pickup
	var bay: Vector3 = job.bay
	var key := KEY_1 if index == 0 else KEY_2
	_key(key, true)
	_key(key, false)
	await _steps(3)
	_expect(_race.job_index == index and _race.phase == Dispatch.Phase.READY and absf(_pallet.position.y - pickup.y) < 0.01,
		"Keyboard selects the job at its configured pickup height")
	if cab != _camera.in_cab:
		_controls.camera_toggle.emit()
	_expect(_camera.in_cab == cab, "Can select the other camera")
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	_trace.clear()
	await _steps(45)
	_expect(_race.phase == Dispatch.Phase.RUNNING and _race.elapsed > 0.5, "Enter starts the job")
	var slot := "%s_%d" % [job.id, _truck.profile_index]
	_expect(_race.ghost.visible == (_best_traces.has(slot) and not cab and _race.ghost_enabled),
		"Ghost shows in chase view once a best run is saved: " + slot)
	_send_pedal_touch(0.40, true)
	_expect(_controls.drive > 0.15 and _controls.drive < 0.40, "Touch pedal can creep")
	_send_pedal_touch(0.40, false)

	if raised:
		await _lift(1.0, 72)
	await _move_until(0.63, func() -> bool: return _truck.position.z < pickup.z + 3.4)
	await _move_until(0.26, func() -> bool: return _truck.position.z < _pallet.position.z + 1.67)
	await _brake()
	await _lift(1.0, 52 if raised else 42)
	await _steps(30)
	_expect(_race.collected, "Lifted pickup registers: " + job.id)

	await _move_until(-0.53, func() -> bool: return _truck.position.z > pickup.z + 3.25)
	if raised:
		await _brake()
		await _lift(-1.0, 93)
		await _steps(30)
	_expect(_pallet.position.y > 0.10, "Pallet is clear of the floor and shelf: " + job.id)
	var turn_start := -0.55 if raised else 3.0
	await _move_until(-0.55, func() -> bool: return _truck.position.z > turn_start)
	var sign := 1.0 if raised else -1.0
	_controls.steer = sign
	await _move_until(-0.44, func() -> bool: return _truck.rotation.y * sign > (1.25 if raised else 1.32), 270)
	_controls.steer = 0.0
	await _move_until(-0.44, func() -> bool: return (_pallet.position.x - bay.x) * sign > -0.15, 320)
	await _brake()
	_expect(absf(_pallet.position.x - bay.x) < 0.7 and absf(_pallet.position.z - bay.z) < 0.65,
		"Truck drives the carried pallet into bay %s, pallet at %s" % [job.number, _pallet.position])
	await _lift(-1.0, 56)
	await _steps(30)
	_expect(_race.phase == Dispatch.Phase.RUNNING, "Set-down alone does not finish")
	await _move_until(-0.33, func() -> bool: return _race.mast.pallet_is_clear(_pallet), 120)
	await _brake()
	await _steps(40)
	_expect(_race.phase == Dispatch.Phase.FINISHED, "Driven job finishes: %s (%s)" % [job.id, _pallet.position])
	if _race.phase == Dispatch.Phase.FINISHED:
		print("Delivered %s pickup in %s view in %.2f s." % [job.id, "cab" if cab else "chase", _race.elapsed])
	var finished_time := _race.elapsed
	await _steps(25)
	_expect(is_equal_approx(_race.elapsed, finished_time), "Finish stops the clock")
	var saved := ConfigFile.new()
	_expect(saved.load(_race.best_path) == OK and saved.has_section_key("times", job.id), "Local best persisted per job")
	_check_run_medal(saved, job.id, finished_time)


func _drive_switchback(profile: int) -> void:
	if _race.phase != Dispatch.Phase.READY:
		_race.hud.dispatch_pressed.emit()
		await _steps(3)
	_race.select_truck(profile)
	# Open the course through each of its normal selection paths.
	if profile == 0:
		_race.hud._switchback.pressed.emit()
	else:
		_key(KEY_7, true)
		_key(KEY_7, false)
	await _steps(3)
	var job := Dispatch.SWITCHBACK_JOB
	var pickup: Vector3 = job.pickup
	var bay: Vector3 = job.bay
	var saved := ConfigFile.new()
	saved.load(_race.best_path)
	var previous := float(saved.get_value("times", job.id, INF))
	_expect(_race.jobs[_race.job_index].id == job.id and not _race.hud._lessons.visible,
		"Switchback opens as a timed race")
	_camera.set_cab_view(profile == 1)
	_race.start_or_restart()
	await _steps(45)
	var extension: RigidBody3D = _race.warehouse.get_node("SwitchbackRacks/SouthExtension1")
	var extension_spawn := extension.position
	_expect(not extension.freeze, "Switchback extension is physical during the race")
	await _lift(1.0, 72)
	await _move_until(0.50, func() -> bool: return _truck.position.z < pickup.z + 3.4)
	await _move_until(0.26, func() -> bool: return _truck.position.z < _pallet.position.z + 1.67)
	await _brake()
	await _lift(1.0, 40)
	_controls.tilt = 1.0
	await _steps(16)
	_controls.tilt = 0.0
	_expect(_race.collected, "Switchback pallet is lifted off the shelf")
	await _move_until(-0.45, func() -> bool: return _truck.position.z > pickup.z + 3.25)
	await _brake()
	await _lift(-1.0, 80)
	_expect(_pallet.position.y > 0.10, "Switchback pallet stays clear at travel height")

	var turn_z := -0.85 if profile == 0 else -0.20
	await _move_until(-0.45, func() -> bool: return _truck.position.z > turn_z)
	_controls.steer = 1.0
	await _move_until(-0.36, func() -> bool: return _truck.rotation.y > 1.54, 270)
	_controls.steer = 0.0
	var turn_x := 5.1 if profile == 0 else 5.75
	await _move_until(-0.34, func() -> bool: return _truck.position.x > turn_x, 360)
	_controls.steer = -1.0
	await _move_until(-0.34, func() -> bool: return _truck.rotation.y < 0.04, 270)
	_controls.steer = 0.0
	await _move_until(-0.30, func() -> bool: return _pallet.position.z > bay.z - 0.14, 630)
	await _brake()
	_expect(absf(_pallet.position.x - bay.x) < 0.65 and absf(_pallet.position.z - bay.z) < 0.55,
		"Switchback pallet reaches bay with both turns, pallet at %s" % _pallet.position)
	_controls.tilt = -1.0
	await _steps(16)
	_controls.tilt = 0.0
	await _lift(-1.0, 60)
	await _steps(30)
	await _move_until(-0.24, func() -> bool: return _race.mast.pallet_is_clear(_pallet), 135)
	await _brake()
	await _steps(45)
	_expect(_race.phase == Dispatch.Phase.FINISHED, "Completed Switchback with profile %d, pallet at %s" % [
		profile, _pallet.position])
	var run_time := _race.elapsed
	var medal_file := ConfigFile.new()
	medal_file.load(_race.best_path)
	_check_run_medal(medal_file, job.id, run_time)
	_expect(saved.load(_race.best_path) == OK and is_equal_approx(
		float(saved.get_value("times", job.id, 0.0)), minf(previous, _race.elapsed)),
		"Switchback time is saved")
	extension.position += Vector3.BACK
	_race.start_or_restart()
	await _steps(3)
	_expect(extension.position.distance_to(extension_spawn) < 0.03 and not _race.collected,
		"Restart restores Switchback racks and pickup")
	_race.hud.dispatch_pressed.emit()
	await _steps(3)
	_race.select_job(0)
	await _steps(3)
	_expect(not _race.warehouse.has_node("SwitchbackRacks"), "Other jobs keep their original rack layout")
	if _failures == 0:
		print("Delivered Switchback with profile %d in %.2f s." % [profile, run_time])


## The Workyard race from workyard_race.gd's player drive, yielding at the crossing.
func _drive_yard(profile: int) -> void:
	if _race.phase != Dispatch.Phase.READY:
		_race.hud.dispatch_pressed.emit()
		await _steps(3)
	_race.select_truck(profile)
	_race.select_job(2)
	await _steps(3)
	_camera.set_cab_view(false)
	_race.start_or_restart()
	_trace.clear()
	var pallet: RigidBody3D = _race.pallet
	for step: int in 25 * 60:
		var distance := _truck.position.z - pallet.position.z
		if distance <= 1.53:
			break
		_yard_move(0.25 if distance < 3.5 else 0.58, _yard_yielding(-1.0))
		await physics_frame
	_yard_move(0.0, true)
	await _steps(39)
	await _lift(1.0, 39)
	await _steps(25)
	_expect(_race.collected and pallet.position.y > 0.20, "Yard pallet is lifted with profile %d" % profile)
	for step: int in 30 * 60:
		if pallet.position.z >= Yard.PLAYER_BAY.z - 0.15:
			break
		_yard_move(-0.53, _yard_yielding(1.0))
		await physics_frame
	_yard_move(0.0, true)
	await _steps(36)
	await _lift(-1.0, 50)
	_yard_move(-0.52, false)
	await _steps(85)
	_yard_move(0.0, true)
	await _steps(45)
	_controls.brake = false
	_expect(_race.phase == Dispatch.Phase.FINISHED, "Completed the yard with profile %d, pallet at %s" % [
		profile, pallet.position])
	if _race.phase != Dispatch.Phase.FINISHED:
		return
	print("Delivered yard with profile %d in %.2f s." % [profile, _race.elapsed])
	var saved := ConfigFile.new()
	saved.load(_race.best_path)
	_check_run_medal(saved, "yard", _race.elapsed)


func _yard_yielding(direction: float) -> bool:
	var distance := (Yard.Crossing.CROSS_Z - _truck.position.z) * direction
	var edge := 1.4 if direction > 0.0 else 1.75
	return distance > edge and distance < edge + 1.40 and _race.yard.crossing.blocks(_truck.position.x)


func _yard_move(pedal: float, brakes: bool) -> void:
	_controls.brake = brakes
	_controls.drive = 0.0 if brakes else pedal


func _check_delivery_rules() -> void:
	_race.select_job(0)
	await _steps(2)
	_race.start_or_restart()
	await _steps(3)
	var bay: Vector3 = Dispatch.JOBS[0].bay
	_race._reset_body(_pallet, bay, true)
	await _steps(30)
	_expect(_race.phase == Dispatch.Phase.RUNNING, "A load never picked up cannot finish")
	_race.collected = true
	_race._reset_body(_pallet, bay + Vector3(0.94, 0, 0), true)
	await _steps(30)
	_expect(_race.phase == Dispatch.Phase.RUNNING, "Pallet with a corner outside the bay cannot finish")
	_race._reset_body(_pallet, bay + Vector3(-0.4, 0.002, 0), false)
	_pallet.linear_velocity = Vector3(1.0, 0, 0)
	await _steps(6)
	_expect(_race.phase == Dispatch.Phase.RUNNING and is_zero_approx(_race._settled_for),
		"Sliding pallet does not start the settle timer")
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await _steps(2)
	_expect(_race.phase == Dispatch.Phase.RUNNING and not _race.collected and _race.elapsed < 0.06,
		"Restart clears timer and collected state")
	_expect(_truck.position.distance_to(Dispatch.START) < 0.04 and _race.mast.height < 0.06,
		"Restart restores truck and mast")
	_expect(_pallet.position.distance_to(Dispatch.JOBS[0].pickup) < 0.04, "Restart restores the pickup")


func _check_cab_view() -> void:
	_key(KEY_C, true)
	_key(KEY_C, false)
	await _steps(3)
	_expect(_camera.camera.keep_aspect == Camera3D.KEEP_HEIGHT, "Landscape keeps the vertical field of view")
	_expect(_camera.in_cab and _controls.fork_cues.size() == 2, "Cab has two fork-tip cues")
	for point: Vector2 in _controls.fork_cues:
		_expect(_controls._fork_cue_visible(point),
			"Floor fork cue %s avoids the controls in %s" % [point, _controls.size])
	_key(KEY_B, true)
	await _steps(3)
	_expect(_controls.fork_cues.is_empty() and _camera.camera.global_basis.z.dot(_truck.global_basis.z) < -0.99,
		"Held look-back shows a level rear view with no cues")
	_key(KEY_B, false)
	await _steps(3)
	_expect(_controls.fork_cues.size() == 2, "Releasing look-back returns to the forward cues")


func _key(code: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _check_recovery() -> void:
	_race._reset_body(_pallet, Vector3(0, -0.8, 0), true)
	await _steps(3)
	_expect(_race.phase == Dispatch.Phase.RECOVERY and not _controls.driving_enabled, "Missing load goes to recovery")
	_race.start_or_restart()
	await _steps(3)
	_truck.freeze = true
	_truck.rotation.z = PI * 0.5
	await _steps(45)
	_expect(_race.phase == Dispatch.Phase.RECOVERY, "Sustained tip goes to recovery")
	_race.start_or_restart()
	await _steps(3)
	_expect(_race.phase == Dispatch.Phase.RUNNING and _truck.global_basis.y.y > 0.98, "Can restart after a tip")


func _send_pedal_touch(travel: float, pressed: bool) -> void:
	var pedal: Rect2 = _controls._regions.drive
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = pedal.position + Vector2(pedal.size.x * 0.5, pedal.size.y * travel)
	touch.pressed = pressed
	_controls._input(touch)


func _move_until(throttle: float, reached: Callable, limit := 720) -> void:
	_controls.brake = false
	_controls.drive = throttle
	for step: int in limit:
		await physics_frame
		if reached.call() or _race.phase != Dispatch.Phase.RUNNING:
			return
	_expect(false, "Drive target timed out, truck %s, pallet %s, yaw %.2f" % [
		_truck.position, _pallet.position, _truck.rotation.y])


func _brake() -> void:
	_controls.steer = 0.0
	_controls.drive = 0.0
	_controls.brake = true
	await _steps(36)


func _lift(direction: float, frames: int) -> void:
	_controls.lift = direction
	await _steps(frames)
	_controls.lift = 0.0


func _steps(count: int) -> void:
	for step: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)


func _watch() -> void:
	if _race.phase == Dispatch.Phase.RUNNING and _race.is_trial() and not paused:
		_trace.append({"time": _race.elapsed, "truck": _truck.global_transform, "height": _race.mast.height,
			"tilt": _race.mast.tilt, "pallet": _pallet.global_position,
			"steer": TrialGhost.steer_angle(_truck.get_node("Wheels/RearLeft"))})


func _check_run_medal(saved: ConfigFile, id: String, time: float) -> void:
	var profile: int = _truck.profile_index
	var slot := "%s_%d" % [id, profile]
	var medal := Dispatch.medal_for(id, profile, time)
	_expect(_race._run_medal == medal, "Run medal %d matches the table for %s at %.2f s" % [_race._run_medal, slot, time])
	_expect(int(saved.get_value("medals", slot, 0)) >= medal, "Best medal saved for " + slot)
	_expect(_race.hud._medal_result.visible and _race.hud._result_text.text.begins_with(MedalArt.NAMES[medal]),
		"Finish shows the medal: " + _race.hud._result_text.text)
	if _race._new_best:
		_best_traces[slot] = _trace.duplicate()
		_expect(FileAccess.file_exists(_race.ghost_path(id, profile)), "New best saves a ghost for " + slot)
	print("%s finished in %.2f s, %s." % [slot, time, MedalArt.NAMES[medal]])


func _check_medal_table() -> void:
	for profile: int in 2:
		for id: String in Dispatch.MEDAL_TIMES:
			var targets: Array = Dispatch.MEDAL_TIMES[id][profile]
			_expect(targets[0] < targets[1] and targets[1] < targets[2], "Medal times rise from gold to bronze: " + id)
			_expect(Dispatch.medal_for(id, profile, targets[0]) == MedalArt.GOLD
				and Dispatch.medal_for(id, profile, targets[0] + 0.01) == MedalArt.SILVER
				and Dispatch.medal_for(id, profile, targets[1] + 0.01) == MedalArt.BRONZE
				and Dispatch.medal_for(id, profile, targets[2] + 0.01) == MedalArt.NONE,
				"Medal limits for %s with truck %d" % [id, profile])
	_expect(Dispatch.medal_for("practice_floor", 0, 1.0) == MedalArt.NONE, "Practice has no medals")


func _check_ghost() -> void:
	var slot := "floor_0"
	var path := _race.ghost_path("floor", 0)
	var run := TrialGhost.load_run(path)
	var trace: Array = _best_traces.get(slot, [])
	_expect(run.size() >= TrialGhost.STRIDE * 100 and not trace.is_empty(), "Floor ghost reloads with %d samples" % [
		run.size() / TrialGhost.STRIDE])
	print("Ghost file %s is %d bytes for %d samples." % [path.get_file(), FileAccess.get_file_as_bytes(path).size(),
		run.size() / TrialGhost.STRIDE])
	var replay := TrialGhost.new()
	replay.samples = run
	var worst := 0.0
	for fraction: float in [0.15, 0.4, 0.65, 0.9]:
		var point: Dictionary = trace[int(trace.size() * fraction)]
		# The watcher runs before Dispatch adds this tick to the clock.
		var pose := replay.pose_at(point.time + 1.0 / 60.0)
		var gap: float = (pose.truck as Transform3D).origin.distance_to((point.truck as Transform3D).origin)
		var turn: float = (pose.truck as Transform3D).basis.get_rotation_quaternion().angle_to(
			(point.truck as Transform3D).basis.get_rotation_quaternion())
		var load_gap: float = (pose.pallet as Transform3D).origin.distance_to(point.pallet)
		var steer_gap: float = absf(pose.steer[0] - point.steer)
		worst = maxf(worst, gap)
		_expect(gap < 0.04 and turn < 0.02 and load_gap < 0.04 and absf(pose.height - point.height) < 0.02
			and absf(pose.tilt - point.tilt) < 0.01 and steer_gap < 0.05,
			"Ghost follows the saved run at %.2f s: %.3f m, %.3f rad, pallet %.3f m, steer %.3f rad" % [
				point.time, gap, turn, load_gap, steer_gap])
	var widest := 0.0
	for point: Dictionary in trace:
		widest = maxf(widest, absf(replay.pose_at(point.time + 1.0 / 60.0).steer[0] - point.steer))
	var lock := 0.0
	for index: int in range(TrialGhost.STEER, run.size(), TrialGhost.STRIDE):
		lock = maxf(lock, absf(run[index]))
	_expect(lock > 0.5 and widest < 0.25, "Ghost records the steering: lock %.2f rad, widest gap %.3f rad" % [lock, widest])
	replay.free()
	print("Ghost playback is within %.4f m of the recorded run, steer within %.3f rad." % [worst, widest])
	_check_old_ghost(path, run)

	_race.select_job(0)
	await _steps(3)
	_camera.set_cab_view(false)
	_race.start_or_restart()
	await _steps(90)
	var ghost := _race.ghost
	var expected := ghost.pose_at(_race.elapsed)
	_expect(ghost.visible and ghost.truck_pivot().transform.origin.distance_to((expected.truck as Transform3D).origin) < 0.001,
		"Ghost plays back in chase view on the next attempt")
	# Ghost mast parts land where the real mast's parts would.
	var mast = _race.mast
	mast.height = 1.3
	mast.tilt = 0.12
	mast._update_shapes()
	ghost.pose_mast(mast.height, mast.tilt, mast.side_shift, mast.half_spacing)
	var pivots := ghost.mast_pivots()
	var real: Array[Transform3D] = [mast.transform * mast._rails.transform,
		mast.transform * mast._rails.transform * mast._middle_rails.transform * mast._inner_rails.transform,
		mast.transform * mast._carriage.transform]
	for chain: Node3D in mast._chains:
		real.append(real[1] * chain.transform)
	for tine: Node3D in mast._tines:
		real.append(tine.transform)
	real.append(mast._backrest.transform)
	var matched := pivots.size() == real.size()
	for index: int in mini(pivots.size(), real.size()):
		matched = matched and pivots[index].transform.is_equal_approx(real[index])
	_expect(matched, "Ghost mast pose matches the truck's mast")
	_expect(ghost.get_child_count() > 0 and ghost.truck_pivot().get_child_count() > 10, "Ghost is built from the truck art")
	# Wheels steer and roll with the recording.
	var turned := 0
	for index: int in range(0, ghost.samples.size(), TrialGhost.STRIDE):
		if absf(ghost.samples[index + TrialGhost.STEER]) > absf(ghost.samples[turned + TrialGhost.STEER]):
			turned = index
	var turn_time: float = ghost.samples[turned]
	ghost.show_at(turn_time)
	var rear: Node3D = ghost.truck_pivot().get_node("RearLeft")
	var front: Node3D = ghost.truck_pivot().get_node("FrontLeft")
	var recorded: float = ghost.samples[turned + TrialGhost.STEER]
	_expect(ghost.wheel_pivots().size() == 4 and absf(TrialGhost.steer_angle(rear) - recorded) < 0.001
		and absf(recorded) > 0.5 and absf(TrialGhost.steer_angle(front)) < 0.001,
		"Ghost rear wheels follow the recorded steer, %.3f against %.3f rad" % [TrialGhost.steer_angle(rear), recorded])
	var tire: Node3D = rear.get_child(0)
	var rolled := tire.basis
	ghost.show_at(turn_time + 0.5)
	_expect(tire.get_child_count() > 0 and not tire.basis.is_equal_approx(rolled), "Ghost tires roll as the run moves")
	var driver := ghost.operator()
	var driver_meshes := driver.find_children("*", "MeshInstance3D", true, false) if driver != null else []
	_expect(driver != null and driver.get_parent() == ghost.truck_pivot() and driver_meshes.size() >= 5
		and driver.body_index() == _race._operator.body_index(),
		"Ghost has the player's operator in the cab")
	var shadows := true
	for part: Node in ghost.find_children("*", "MeshInstance3D", true, false):
		shadows = shadows and (part as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
			and (part as MeshInstance3D).material_override == TrialGhost.material()
	for part: Node in driver_meshes:
		shadows = shadows and (part as MeshInstance3D).material_override == TrialGhost.material()
	_expect(shadows and ghost.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"Ghost has no shadows or collision and shares one material")

	_race.hud._ghost.pressed.emit()
	await _steps(2)
	var options := ConfigFile.new()
	options.load(_race.options_path)
	_expect(not ghost.visible and not _race.ghost_enabled and options.get_value("play", "ghost", true) == false,
		"Turning the ghost off hides it and saves the option")
	_race.hud._ghost.pressed.emit()
	await _steps(2)
	_expect(ghost.visible, "Turning the ghost back on shows it")
	_race.start_or_restart()
	_camera.set_cab_view(true)
	await _steps(20)
	_expect(not ghost.visible, "Ghost hides in cab view while it is around the cab")
	_camera.set_cab_view(false)
	_race.hud.dispatch_pressed.emit()
	await _steps(3)
	_race.select_job(3)
	await _steps(3)
	_race.start_or_restart()
	await _steps(20)
	_expect(not ghost.visible and not ghost.has_run(), "Practice has no ghost")
	_race.hud.dispatch_pressed.emit()
	await _steps(3)


## A version 1 ghost file, from before steering was recorded, still plays with straight wheels.
func _check_old_ghost(path: String, run: PackedFloat32Array) -> void:
	var count := run.size() / TrialGhost.STRIDE
	var old := PackedFloat32Array()
	for index: int in count:
		old.append_array(run.slice(index * TrialGhost.STRIDE, index * TrialGhost.STRIDE + 19))
	var old_path := path.get_basename() + "-v1.ghost"
	var file := FileAccess.open_compressed(old_path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	file.store_32(TrialGhost.MAGIC)
	file.store_16(1)
	file.store_16(19)
	file.store_32(count)
	file.store_buffer(old.to_byte_array())
	file.close()
	var loaded := TrialGhost.load_run(old_path)
	DirAccess.remove_absolute(old_path)
	var straight := loaded.size() == run.size()
	for index: int in range(0, loaded.size(), TrialGhost.STRIDE):
		straight = straight and loaded[index + TrialGhost.STEER] == 0.0 and loaded[index + TrialGhost.STEER + 1] == 0.0 \
			and loaded[index + 1] == run[index + 1] and loaded[index + 18] == run[index + 18]
	var replay := TrialGhost.new()
	replay.samples = loaded
	var pose := replay.pose_at(replay.duration() * 0.5)
	_expect(straight and replay.has_run() and pose.steer == [0.0, 0.0],
		"Version 1 ghost file loads with %d samples and straight wheels" % (loaded.size() / TrialGhost.STRIDE))
	replay.free()


func _check_old_best_file() -> void:
	var path := "user://test-old-best-%d.cfg" % Time.get_ticks_usec()
	var old := ConfigFile.new()
	old.set_value("times", "floor", 21.0)
	old.set_value("times", "raised", 35.0)
	old.set_value("times", "yard", 50.0)
	old.save(path)
	var game := MAIN.instantiate()
	game.best_path = path
	game.options_path = _race.options_path
	root.add_child(game)
	_expect(game.best_medal("floor", 0) == MedalArt.GOLD and game.best_medal("floor", 1) == MedalArt.GOLD
		and game.best_medal("raised", 0) == MedalArt.SILVER and game.best_medal("yard", 1) == MedalArt.NONE
		and game.best_medal("switchback", 0) == MedalArt.NONE,
		"Old best times file loads and earns medals from its times")
	_expect(is_equal_approx(game.best_time("raised", 1), 35.0), "Old course time counts for each truck")
	var saved := ConfigFile.new()
	saved.load(path)
	_expect(saved.get_value("medals", "raised_0", 0) == MedalArt.SILVER and saved.get_value("times", "floor") == 21.0,
		"Medals from old times are saved next to them")
	game.queue_free()
	await _steps(2)
	DirAccess.remove_absolute(path)
	# Medals saved under the first table move up when the new table grades their time higher.
	var first := ConfigFile.new()
	first.set_value("file", "medals", 1)
	first.set_value("truck_times", "floor_0", 30.0)
	first.set_value("medals", "floor_0", MedalArt.BRONZE)
	first.set_value("truck_times", "yard_1", 90.0)
	first.save(path)
	game = MAIN.instantiate()
	game.best_path = path
	game.options_path = _race.options_path
	root.add_child(game)
	saved.load(path)
	_expect(game.best_medal("floor", 0) == MedalArt.SILVER and game.best_medal("yard", 1) == MedalArt.NONE
		and saved.get_value("medals", "floor_0", 0) == MedalArt.SILVER and saved.get_value("file", "medals", 0) == Dispatch.MEDAL_TABLE,
		"Medals from an older table are worked out again from the saved times")
	game.queue_free()
	await _steps(2)
	DirAccess.remove_absolute(path)


func _clean_up() -> void:
	var ghosts := _race.best_path.get_basename() + "_ghosts"
	for file: String in DirAccess.get_files_at(ghosts):
		DirAccess.remove_absolute(ghosts.path_join(file))
	DirAccess.remove_absolute(ghosts)
	DirAccess.remove_absolute(_race.best_path)
	DirAccess.remove_absolute(_race.options_path)
