extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const Dispatch := preload("res://scripts/dispatch.gd")

var _race: Dispatch
var _truck: RigidBody3D
var _pallet: RigidBody3D
var _controls
var _camera
var _failures := 0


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
	if "--switchback" in OS.get_cmdline_user_args():
		for profile in 2:
			await _drive_switchback(profile)
		DirAccess.remove_absolute(_race.best_path)
		DirAccess.remove_absolute(_race.options_path)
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
	await _check_delivery_rules()
	await _check_recovery()
	DirAccess.remove_absolute(_race.best_path)
	DirAccess.remove_absolute(_race.options_path)
	if _failures == 0:
		print("Timed jobs passed: both courses in both cameras, keyboard shortcuts, cab cues, delivery and recovery.")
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
	await _steps(45)
	_expect(_race.phase == Dispatch.Phase.RUNNING and _race.elapsed > 0.5, "Enter starts the job")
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
		print("Delivered %s pickup in %s view." % [job.id, "cab" if cab else "chase"])
	var finished_time := _race.elapsed
	await _steps(25)
	_expect(is_equal_approx(_race.elapsed, finished_time), "Finish stops the clock")
	var saved := ConfigFile.new()
	_expect(saved.load(_race.best_path) == OK and saved.has_section_key("times", job.id), "Local best persisted per job")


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
		print("Delivered Switchback with profile %d." % profile)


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
