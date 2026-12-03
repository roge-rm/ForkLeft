extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const Dispatch := preload("res://scripts/dispatch.gd")
const TrialGhost := preload("res://scripts/trial_ghost.gd")
const MedalArt := preload("res://scripts/medal_art.gd")
const Yard := preload("res://scripts/workyard.gd")
const JobHUD := preload("res://scripts/job_hud.gd")
const Truck := preload("res://scripts/truck.gd")
const Venues := preload("res://scripts/venue_catalogue.gd")
const Pallet := preload("res://scripts/pallet.gd")
## Where the stills go: FORKLEFT_STILLS if set, otherwise build/stills.
var STILLS: String = OS.get_environment("FORKLEFT_STILLS").path_join("") if OS.has_environment("FORKLEFT_STILLS") \
	else ProjectSettings.globalize_path("res://build/stills/")
## Site courses and the trucks driven through each one.
const SITE_RUNS := {
	9: [Truck.STARTER, Truck.COMPACT, Truck.STAND_UP],
	10: [Truck.REACH],
	11: [Truck.ROUGH_NIMBLE, Truck.ROUGH_HEAVY, Truck.INDUSTRIAL],
	12: [Truck.HANDLER],
}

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
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--site="):
			var index := int(arg.trim_prefix("--site="))
			for profile: int in SITE_RUNS[index]:
				await _drive_site(index, profile)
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
	for index: int in SITE_RUNS:
		for profile: int in SITE_RUNS[index]:
			await _drive_site(index, profile)
	await _check_course_trucks()
	await _check_crossing_penalty()
	_race.hud.dispatch_pressed.emit()
	await _steps(3)
	_race.select_job(0)
	await _steps(3)
	_race.select_truck(0)
	await _check_delivery_rules()
	await _check_recovery()
	_check_medal_table()
	await _check_ghost()
	await _check_reach_ghost()
	await _check_old_best_file()
	_clean_up()
	if _failures == 0:
		print("Timed jobs passed: both courses in both cameras, the yard with both trucks, the four site courses with each truck, keyboard shortcuts, cab cues, delivery, recovery, medals and ghost.")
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


## Opens a site course with `profile`, drives it, then checks the time, medal, ghost and replay.
func _drive_site(index: int, profile: int) -> void:
	if _race.phase != Dispatch.Phase.READY:
		_race.hud.dispatch_pressed.emit()
		await _steps(3)
	_race.hud._course_buttons[index].pressed.emit()
	await _steps(3)
	var job: Dictionary = _race.jobs[index]
	_race.hud._truck_buttons[profile].pressed.emit()
	await _steps(3)
	var load: Pallet = _race.pallet
	var pickup: Vector3 = job.pickup
	_expect(_race.job_index == index and _truck.profile_index == profile and _race.phase == Dispatch.Phase.READY,
		"%s opens with %s" % [job.id, Truck.PROFILES[profile].name])
	_expect(load != _race.get_node("PracticePallet") and load.position.distance_to(pickup) < 0.05
		and not _race.get_node("PracticePallet").visible, "%s has its own load at the pickup, %s" % [job.id, load.position])
	_expect(_race.hud._truck_buttons[profile].visible and _race.hud._truck_buttons[profile].button_pressed
		and _race.hud._trial_trucks.visible and not _race.hud._truck.visible, "Truck row shows the truck in use")
	_expect(_race.hud._medal_targets.visible and _race.hud._target_times[0].text == "%.1f s" % Dispatch.medal_targets(job.id, profile)[0],
		"Menu shows the medal targets for %s" % job.id)
	await _still("%s-%d-ready" % [job.id, profile])
	_camera.set_cab_view(false)
	var slot := "%s_%d" % [job.id, profile]
	var previous_best := _race.best_time(job.id, profile)
	_race.start_or_restart()
	_trace.clear()
	await _steps(3)
	_expect(_race.ghost.visible == (previous_best > 0.0 and _race.ghost_enabled), "Ghost shows once a best run is saved: " + slot)
	match index:
		9: await _drive_pine(job, load)
		10: await _drive_northline(job, load)
		11: await _drive_willow(job, load)
		12: await _drive_port(job, load)
	await _steps(40)
	_expect(_race.phase == Dispatch.Phase.FINISHED, "Driven site course finishes: %s with %s, load at %s, truck at %s, %s" % [
		job.id, Truck.PROFILES[profile].name, load.position, _truck.position, _race._recovery_message])
	if _race.phase != Dispatch.Phase.FINISHED:
		_race.hud.dispatch_pressed.emit()
		await _steps(3)
		return
	print("Delivered %s with %s in %.2f s." % [job.id, Truck.PROFILES[profile].name, _race.elapsed])
	await _still("%s-%d-finish" % [job.id, profile])
	var saved := ConfigFile.new()
	saved.load(_race.best_path)
	_check_run_medal(saved, job.id, _race.run_time())
	_expect(is_equal_approx(_race.best_time(job.id, profile), _race.run_time() if previous_best <= 0.0 else minf(previous_best, _race.run_time()))
		and saved.has_section_key("truck_times", slot), "Best time saved for " + slot)
	if _race._new_best:
		_check_replay(job.id, profile, _trace)
	# Restart puts the load back at the pickup and shows the ghost of this run.
	_race.start_or_restart()
	await _steps(30)
	_expect(_race.phase == Dispatch.Phase.RUNNING and _race.pallet == load and load.position.distance_to(pickup) < 0.06
		and not _race.collected, "Restart puts the %s load back" % job.id)
	_expect(_race.ghost.visible and _race.ghost.has_run(), "Ghost replays on the next attempt at " + job.id)
	if index == 9:
		await _still("%s-%d-ghost" % [job.id, profile], 60)
	_race.hud.dispatch_pressed.emit()
	await _steps(3)


## The saved ghost for a course follows the run it was recorded from.
func _check_replay(id: String, profile: int, trace: Array) -> void:
	var run := TrialGhost.load_run(_race.ghost_path(id, profile))
	_expect(run.size() >= TrialGhost.STRIDE * 50 and trace.size() > 10, "Ghost saved for %s_%d" % [id, profile])
	if trace.size() <= 10:
		return
	var replay := TrialGhost.new()
	replay.samples = run
	var worst := 0.0
	var load_worst := 0.0
	for fraction: float in [0.2, 0.5, 0.8]:
		var point: Dictionary = trace[int(trace.size() * fraction)]
		var pose := replay.pose_at(point.time + 1.0 / 60.0)
		worst = maxf(worst, (pose.truck as Transform3D).origin.distance_to((point.truck as Transform3D).origin))
		load_worst = maxf(load_worst, (pose.pallet as Transform3D).origin.distance_to(point.pallet))
	replay.free()
	_expect(worst < 0.06 and load_worst < 0.06, "Ghost follows the %s_%d run: truck %.3f m, load %.3f m" % [
		id, profile, worst, load_worst])


## Steers toward `lane_x` while driving along -Z (forward) or +Z (reverse), for a truck facing -Z.
func _hold_lane(lane_x: float, reverse: bool) -> void:
	var error := lane_x - _truck.position.x
	var yaw: float = _truck.rotation.y
	if reverse:
		_controls.steer = clampf((clampf(error * 0.5, -0.4, 0.4) - yaw) * 2.2, -1.0, 1.0)
	else:
		_controls.steer = clampf((yaw + clampf(error * 0.5, -0.4, 0.4)) * 2.2, -1.0, 1.0)


func _drive_lane(throttle: float, lane: Callable, reached: Callable, limit := 1800, wait := Callable()) -> void:
	_controls.brake = false
	for step: int in limit:
		if reached.call() or _race.phase != Dispatch.Phase.RUNNING:
			_controls.steer = 0.0
			return
		if wait.is_valid() and wait.call():
			_controls.drive = 0.0
			_controls.brake = true
			_controls.steer = 0.0
		else:
			_controls.brake = false
			_controls.drive = throttle
			_hold_lane(lane.call(), throttle < 0.0)
		await physics_frame
	_controls.steer = 0.0
	_expect(false, "Lane drive timed out, truck %s, load %s, yaw %.2f" % [_truck.position, _race.pallet.position, _truck.rotation.y])


func _lift_until(direction: float, reached: Callable, limit := 600) -> void:
	_controls.lift = direction
	for step: int in limit:
		if reached.call():
			break
		await physics_frame
	_controls.lift = 0.0


func _tilt(direction: float, frames: int) -> void:
	_controls.tilt = direction
	await _steps(frames)
	_controls.tilt = 0.0


func _fork_tip_z() -> float:
	var tips: PackedVector3Array = _race.mast.tine_tips()
	return tips[0].z if not tips.is_empty() else _truck.position.z


## Forward through the Pine Market crossing, waiting while staff are on it.
func _drive_pine(job: Dictionary, load: Pallet) -> void:
	var bay: Vector3 = job.bay
	var pickup: Vector3 = job.pickup
	await _drive_lane(0.5, func() -> float: return pickup.x,
		func() -> bool: return _fork_tip_z() < load.position.z - 0.30)
	await _brake()
	await _lift_until(1.0, func() -> bool: return load.position.y > 0.13)
	await _tilt(1.0, 16)
	_expect(_race.collected, "Produce pallet is lifted")
	await _still("pine_crossing-carry", 20)
	var lane := func() -> float:
		return lerpf(pickup.x, bay.x, clampf(inverse_lerp(4.0, -4.0, _truck.position.z), 0.0, 1.0))
	var crossing_wait := func() -> bool: return _race._crossing_wait and _truck.position.z > 2.6
	await _drive_lane(1.0, lane, func() -> bool: return load.position.z < bay.z + 3.6, 1800, crossing_wait)
	await _drive_lane(0.25, lane, func() -> bool: return load.position.z < bay.z + 0.2)
	await _brake()
	await _tilt(-1.0, 16)
	_expect(is_zero_approx(_race.penalty), "Waiting at the crossing costs no time")
	await _lift_until(-1.0, func() -> bool: return load.position.y < 0.004 and _race.mast.height < 0.02, 200)
	await _steps(10)
	await _drive_lane(-0.4, func() -> float: return bay.x, func() -> bool: return _race.mast.pallet_is_clear(load), 200)
	await _brake()


## Reach up to F2's top shelf, back out and set the pallet down by the freezer door.
func _drive_northline(job: Dictionary, load: Pallet) -> void:
	var pickup: Vector3 = job.pickup
	var bay: Vector3 = job.bay
	var mast = _race.mast
	_controls.lift = 1.0
	await _drive_lane(0.8, func() -> float: return pickup.x, func() -> bool:
		if mast.tine_tips()[0].y > pickup.y - 0.25:
			_controls.lift = 0.0
		return _truck.position.z < -6.5)
	await _lift_until(0.5, func() -> bool: return mast.tine_tips()[0].y >= pickup.y + 0.069)
	await _drive_lane(0.3, func() -> float: return pickup.x, func() -> bool: return _fork_tip_z() < pickup.z + 0.75, 900)
	await _brake()
	_controls.reach = 1.0
	await _steps(127)
	_controls.reach = 0.0
	await _lift_until(0.5, func() -> bool: return load.position.y > pickup.y + 0.12, 120)
	await _steps(2)
	_expect(_race.collected, "Top shelf pallet is lifted, load at %s" % load.position)
	await _still("northline_high_bay-shelf")
	_controls.reach = -1.0
	await _steps(127)
	_controls.reach = 0.0
	await _drive_lane(-0.4, func() -> float: return pickup.x, func() -> bool: return _truck.position.z > -8.6)
	_controls.lift = -1.0
	await _drive_lane(-0.6, func() -> float: return pickup.x, func() -> bool: return load.position.z > bay.z + 0.5)
	await _brake()
	_controls.reach = 1.0
	await _lift_until(-1.0, func() -> bool: return load.position.y < 0.004 and mast.height < 0.03, 600)
	_controls.reach = 0.0
	await _steps(20)
	await _drive_lane(-0.4, func() -> float: return pickup.x, func() -> bool: return mast.pallet_is_clear(load), 200)
	await _brake()


## Down the mud lane in reverse with the load.
func _drive_willow(job: Dictionary, load: Pallet) -> void:
	var pickup: Vector3 = job.pickup
	var bay: Vector3 = job.bay
	await _drive_lane(0.5, func() -> float: return pickup.x,
		func() -> bool: return _fork_tip_z() < load.position.z + load.deck_footprint().y * 0.5 + 0.5)
	await _drive_lane(0.22, func() -> float: return pickup.x,
		func() -> bool: return _fork_tip_z() < pickup.z - load.deck_footprint().y * 0.5 + 0.12)
	await _brake()
	await _lift_until(1.0, func() -> bool: return load.position.y > 0.25)
	await _tilt(1.0, 16)
	_expect(_race.collected, "Willow load is lifted")
	await _still("willow_mud_lane-carry-%d" % _truck.profile_index)
	await _drive_lane(-0.75, func() -> float: return pickup.x, func() -> bool: return load.position.z > bay.z - 2.5)
	await _drive_lane(-0.35, func() -> float: return pickup.x, func() -> bool: return load.position.z > bay.z - 0.05)
	await _brake()
	await _tilt(-1.0, 16)
	await _lift_until(-1.0, func() -> bool: return load.position.y < 0.004 and _race.mast.height < 0.02, 200)
	await _steps(10)
	await _drive_lane(-0.4, func() -> float: return pickup.x, func() -> bool: return _race.mast.pallet_is_clear(load), 240)
	await _brake()


## Lock on the empty, lift it over the stack and set it down on S1.
func _drive_port(job: Dictionary, load: Pallet) -> void:
	var pickup: Vector3 = job.pickup
	var bay: Vector3 = job.bay
	var mast = _race.mast
	_controls.lift = 1.0
	await _drive_lane(0.5, func() -> float: return pickup.x, func() -> bool:
		if mast.height > Pallet.CONTAINER_SIZE.y - 0.06:
			_controls.lift = 0.0
		return _truck.position.z < pickup.z + 3.80)
	await _brake()
	_controls.lift = 0.0
	await _steps(10)
	_tap_locks()
	await _steps(4)
	_expect(load.container_locked, "Handler locks on the empty, truck %s, mast %.2f" % [_truck.position, mast.height])
	await _still("port_mason_stack-locked")
	_controls.lift = 1.0
	await _drive_lane(0.8, func() -> float: return pickup.x, func() -> bool:
		if load.position.y > Pallet.CONTAINER_SIZE.y + 0.25:
			_controls.lift = 0.0
		return load.position.z < bay.z + 4.0)
	await _drive_lane(0.3, func() -> float: return pickup.x, func() -> bool:
		if load.position.y > Pallet.CONTAINER_SIZE.y + 0.25:
			_controls.lift = 0.0
		return load.position.z < bay.z + 0.08)
	_controls.lift = 0.0
	await _brake()
	await _lift_until(-0.6, func() -> bool: return load.position.y < bay.y + 0.01, 300)
	await _steps(30)
	_tap_locks()
	await _steps(10)


func _tap_locks() -> void:
	var event := InputEventScreenTouch.new()
	event.index = 17
	event.position = _controls._regions.locks.get_center()
	event.pressed = true
	_controls._input(event)
	event.pressed = false
	_controls._input(event)
	_controls.brake = true


## Every course opens with each truck that fits it and only those, and each can finish with the
## load placed in the bay. Trucks with a driven time from above are skipped.
func _check_course_trucks() -> void:
	for index: int in JobHUD.TRIAL_INDICES:
		var job: Dictionary = _race.jobs[index]
		if _race.phase != Dispatch.Phase.READY:
			_race.hud.dispatch_pressed.emit()
			await _steps(3)
		_race.select_job(index)
		await _steps(3)
		var trucks: Array = Dispatch.MEDAL_TIMES[job.id].keys()
		var shown := 0
		for profile: int in _race.hud._truck_buttons:
			shown += int(_race.hud._truck_buttons[profile].visible)
		_expect(shown == trucks.size(), "%s shows %d truck buttons" % [job.id, shown])
		for profile: int in Truck.PROFILES.size():
			if profile in trucks:
				continue
			_race.select_truck(profile)
			await _steps(2)
			_expect(_truck.profile_index != profile, "%s refuses the %s" % [job.id, Truck.PROFILES[profile].name])
		for profile: int in trucks:
			if _race.best_time(job.id, profile) > 0.0:
				continue
			await _place_run(index, profile)


## Driving over the Pine Market crossing while staff are on it adds the penalty once per pass.
func _check_crossing_penalty() -> void:
	if _race.phase != Dispatch.Phase.READY:
		_race.hud.dispatch_pressed.emit()
		await _steps(3)
	_race.select_job(9)
	await _steps(3)
	_race.select_truck(Truck.STARTER)
	await _steps(3)
	_race.start_or_restart()
	await _steps(10)
	var job: Dictionary = _race.jobs[9]
	var centre := Venues.PINE_CROSSING.get_center()
	var start_time: float = _race.elapsed
	var next_sample: float = _race._next_sample
	_truck.global_position = _race.work_venue.to_global(Vector3(centre.x, 0.4, centre.y))
	_truck.linear_velocity = Vector3(0, 0, -1.0)
	_race._crossing_wait = true
	_race._check_crossing(job)
	_race._check_crossing(job)
	_expect(is_equal_approx(_race.penalty, job.crossing_penalty)
		and is_equal_approx(_race.run_time() - _race.elapsed, job.crossing_penalty),
		"Crossing while staff are on it adds %.0f s once" % job.crossing_penalty)
	_expect(_race.elapsed - start_time < 1.0 and is_equal_approx(_race._next_sample, next_sample),
		"The penalty stays out of the ghost timeline")
	_race._update_hud()
	_expect(_race.hud._clock.text.begins_with(_race.hud._format_time(_race.run_time())), "The clock shows the penalty")
	_race._crossing_wait = false
	_truck.global_position = _race.work_venue.to_global(Vector3(centre.x, 0.4, centre.y + 8.0))
	_race._check_crossing(job)
	_truck.global_position = _race.work_venue.to_global(Vector3(centre.x, 0.4, centre.y))
	_race._check_crossing(job)
	_expect(is_equal_approx(_race.penalty, job.crossing_penalty), "Crossing while it is clear adds nothing")
	_truck.linear_velocity = Vector3.ZERO
	_race.hud.dispatch_pressed.emit()
	await _steps(3)


func _place_run(index: int, profile: int) -> void:
	var job: Dictionary = _race.jobs[index]
	if _race.phase != Dispatch.Phase.READY:
		_race.hud.dispatch_pressed.emit()
		await _steps(3)
	_race.select_truck(profile)
	await _steps(3)
	var load: Pallet = _race.pallet
	var pickup: Vector3 = job.pickup
	_expect(_truck.profile_index == profile and load.position.distance_to(pickup) < 0.05,
		"%s opens with the %s" % [job.id, Truck.PROFILES[profile].name])
	_race.start_or_restart()
	await _steps(30)
	_expect(_race.phase == Dispatch.Phase.RUNNING and _truck.grounded and _truck.global_basis.y.y > 0.97,
		"%s with the %s starts on its wheels" % [job.id, Truck.PROFILES[profile].name])
	var bay: Vector3 = job.bay
	var bay_gap := 0.002 if bay.y <= 0.0 else 0.004
	_race.collected = true
	_race._reset_body(load, bay + Vector3.UP * bay_gap, false)
	await _steps(60)
	_expect(_race.phase == Dispatch.Phase.FINISHED, "%s finishes with the %s load placed (%s)" % [
		job.id, Truck.PROFILES[profile].name, load.position])
	if _race.phase == Dispatch.Phase.FINISHED:
		var saved := ConfigFile.new()
		saved.load(_race.best_path)
		var slot := "%s_%d" % [job.id, profile]
		_expect(saved.has_section_key("truck_times", slot) and int(saved.get_value("medals", slot, 0)) == MedalArt.GOLD,
			"Time and medal saved for " + slot)
	_race.hud.dispatch_pressed.emit()
	await _steps(3)


func _still(label: String, frames := 0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await _steps(frames)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(STILLS)
	var image := root.get_texture().get_image()
	_expect(image.save_png(STILLS + "m8-" + label + ".png") == OK, "Saved still " + label)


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
			"tilt": _race.mast.tilt, "pallet": _race.pallet.global_position,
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
	for id: String in Dispatch.MEDAL_TIMES:
		for profile: int in Dispatch.MEDAL_TIMES[id]:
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


## The Reach truck's ghost slides its mast out and back with the run, and a version 2 file
## from before reach was recorded still loads with the mast retracted.
func _check_reach_ghost() -> void:
	var path := _race.ghost_path("northline_high_bay", Truck.REACH)
	var run := TrialGhost.load_run(path)
	var widest := 0.0
	var widest_at := 0
	for index: int in range(0, run.size(), TrialGhost.STRIDE):
		if run[index + TrialGhost.REACH] > widest:
			widest = run[index + TrialGhost.REACH]
			widest_at = index
	_expect(run.size() >= TrialGhost.STRIDE * 50 and widest > 0.6,
		"Reach ghost records the mast sliding out, %.2f m at most" % widest)
	_race.select_job(10)
	await _steps(3)
	_camera.set_cab_view(false)
	_race.start_or_restart()
	await _steps(10)
	var ghost := _race.ghost
	var mast = _race.mast
	_expect(ghost.has_run() and _truck.profile_index == Truck.REACH, "Northline ghost loads for the Reach truck")
	ghost.show_at(run[widest_at])
	var pivots := ghost.mast_pivots()
	var slide: Node3D = pivots.back()
	_expect(slide.name == "ReachSlide" and absf(slide.position.z - (mast.position.z - widest)) < 0.001,
		"Ghost reach slide is out %.2f m at the widest sample (z %.3f)" % [widest, slide.position.z])
	# Ghost mast parts land where the real mast's parts would with the mast slid out.
	mast.reach_extension = 0.45
	mast.height = 2.2
	mast._sway = 0.0
	mast._update_shapes()
	ghost.pose_mast(mast.height, mast.tilt, mast.side_shift, mast.half_spacing, mast.reach_extension)
	pivots = ghost.mast_pivots()
	var carriage: Transform3D = mast.transform * mast._carriage.transform
	_expect(pivots[2].transform.origin.distance_to(carriage.origin) < 0.001
		and pivots[0].transform.origin.distance_to((mast.transform * mast._rails.transform).origin) < 0.001
		and slide.position.distance_to(mast._reach_slide.position) < 0.001,
		"Ghost carriage, rails and slide follow the reach: carriage %s against %s" % [
			pivots[2].transform.origin, carriage.origin])
	_race.hud.dispatch_pressed.emit()
	await _steps(3)
	# Version 2 file: the same run without the reach value.
	var count := run.size() / TrialGhost.STRIDE
	var old := PackedFloat32Array()
	for index: int in count:
		old.append_array(run.slice(index * TrialGhost.STRIDE, index * TrialGhost.STRIDE + 21))
	var old_path := path.get_basename() + "-v2.ghost"
	var file := FileAccess.open_compressed(old_path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	file.store_32(TrialGhost.MAGIC)
	file.store_16(2)
	file.store_16(21)
	file.store_32(count)
	file.store_buffer(old.to_byte_array())
	file.close()
	var loaded := TrialGhost.load_run(old_path)
	DirAccess.remove_absolute(old_path)
	var retracted := loaded.size() == run.size()
	for index: int in range(0, loaded.size(), TrialGhost.STRIDE):
		retracted = retracted and loaded[index + TrialGhost.REACH] == 0.0 \
			and loaded[index + TrialGhost.STEER] == run[index + TrialGhost.STEER]
	var replay := TrialGhost.new()
	replay.samples = loaded
	var pose := replay.pose_at(run[widest_at])
	_expect(retracted and replay.has_run() and pose.reach == 0.0,
		"Version 2 ghost file loads with %d samples and the mast retracted" % (loaded.size() / TrialGhost.STRIDE))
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
	_expect(game.best_medal("floor", Truck.STARTER) == MedalArt.NONE and game.best_medal("pine_crossing", Truck.STARTER) == MedalArt.NONE
		and game.best_medal("port_mason_stack", Truck.HANDLER) == MedalArt.NONE and game.best_time("floor", Truck.STAND_UP) <= 0.0,
		"Old course times stay with the first two trucks and new trucks start without medals")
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
	# A file from the second table, before the extra trucks and site courses, keeps its slots.
	var second := ConfigFile.new()
	second.set_value("file", "medals", 2)
	second.set_value("truck_times", "floor_0", 25.0)
	second.set_value("medals", "floor_0", MedalArt.GOLD)
	second.set_value("truck_times", "yard_1", 30.0)
	second.set_value("medals", "yard_1", MedalArt.SILVER)
	second.save(path)
	game = MAIN.instantiate()
	game.best_path = path
	game.options_path = _race.options_path
	root.add_child(game)
	saved.load(path)
	_expect(game.best_medal("floor", 0) == MedalArt.GOLD and game.best_medal("yard", 1) == MedalArt.SILVER
		and game.best_medal("floor", Truck.STARTER) == MedalArt.NONE and game.best_medal("willow_mud_lane", Truck.ROUGH_NIMBLE) == MedalArt.NONE
		and saved.get_value("file", "medals", 0) == Dispatch.MEDAL_TABLE,
		"A file from before the new trucks and courses loads with its medals")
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
