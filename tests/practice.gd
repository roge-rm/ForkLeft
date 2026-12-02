extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Dispatch := preload("res://scripts/dispatch.gd")

var _race: Dispatch
var _failures := 0
var _best_path := "user://test-practice-times-%d.cfg" % Time.get_ticks_usec()
var _options_path := _best_path + ".options"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if "--fork-fit" in OS.get_cmdline_user_args():
		_open_game()
		root.size = Vector2i(800, 360)
		await _fork_fit_lesson()
		_expect(not _race.ghost.visible and not _race.ghost.has_run() and _race._recording.is_empty()
			and not DirAccess.dir_exists_absolute(_race.best_path.get_basename() + "_ghosts"),
			"Practice records and shows no ghost")
		DirAccess.remove_absolute(_options_path)
		if _failures == 0:
			print("Fork fit passed: Compact selection, both manual adjustments, physical delivery and no ghost.")
		quit(mini(_failures, 1))
		return
	var best := ConfigFile.new()
	best.set_value("times", "floor", 32.0)
	_expect(best.save(_best_path) == OK, "Seed a best from the original warehouse job")
	_open_game()
	root.size = Vector2i(800, 360)
	_race.select_job(0)
	await _steps(4)
	_expect("Best  00:32.00" in _race.hud._clock.text, "Previous best is read")
	_expect(_race.pallet.mass == 1050.0 and "1050 kg" in _race.hud._objective.text,
		"Counterbalance starts with its original warehouse load and visible weight")
	_race.hud._practice.pressed.emit()
	await _steps(3)
	_expect(_race.job_index == 3 and _race.hud._lessons.visible, "Practice opens the reversing lesson")
	var dispatch_rect: Rect2 = _race.hud._dispatch_panel.get_global_rect()
	_expect(dispatch_rect.size.x < _race.controls.size.x * 0.75
		and absf(dispatch_rect.get_center().x - _race.controls.size.x * 0.5) < 2.0,
		"Dispatch stays compact and centred on a wide display")
	await _reverse_lesson()
	await _lift_lesson(false)
	await _lift_lesson(true)
	_expect(best.load(_best_path) == OK and best.get_section_keys("times") == PackedStringArray(["floor"]),
		"Training leaves race best times intact")
	await _check_options()
	await _check_compact_loads()
	DirAccess.remove_absolute(_best_path)
	DirAccess.remove_absolute(_options_path)
	if _failures == 0:
		print("Practice passed: physical lessons, pause and restart, options, bests and Compact warehouse loads.")
	quit(mini(_failures, 1))


func _reverse_lesson() -> void:
	_race.hud._action.pressed.emit()
	await _steps(28)
	_expect(_race.phase == Dispatch.Phase.RUNNING and not _race.pallet.visible and not _race.controls.fork_controls,
		"Reversing runs without a load")
	_expect(_race.hud._race_header.is_visible_in_tree() and _race.hud._race_pause.is_visible_in_tree()
		and not _race.hud._dispatch.is_visible_in_tree() and not _race.hud._action.is_visible_in_tree(),
		"Active race has an objective, timer and Pause without dispatch controls")
	_race.controls.drive = -0.55
	_race.controls.brake = false
	await _steps(28)
	var previous_time := _race.elapsed
	var previous_position := _race.truck.position
	_race.notification(NOTIFICATION_APPLICATION_PAUSED)
	_expect(paused and _race.controls.drive == 0.0 and _race.hud._pause.text == "Resume",
		"Suspend clears held controls and presents Resume")
	await _steps(25)
	_expect(is_equal_approx(previous_time, _race.elapsed) and previous_position.is_equal_approx(_race.truck.position),
		"Suspended clock and physics stay still")
	_race.notification(NOTIFICATION_APPLICATION_RESUMED)
	_expect(paused, "Returning to the app waits for Resume")
	_race.hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_expect(not paused and _race.controls.drive == 0.0, "Back resumes without restarting held input")
	_race.hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_expect(paused, "Back pauses an active job")
	_expect(_race.hud._restart.is_visible_in_tree() and _race.hud._camera.is_visible_in_tree()
		and _race.hud._dispatch_exit.is_visible_in_tree(),
		"Pause shows Restart, Camera and Dispatch")
	_race.hud._camera.pressed.emit()
	_expect(not paused and _race.camera_rig.in_cab and _race.elapsed == previous_time,
		"Camera selection resumes the same job in cab view")
	_race.hud._race_pause.pressed.emit()
	_race.hud._camera.pressed.emit()
	_expect(not paused and not _race.camera_rig.in_cab, "Pause switches back to chase view")
	_race.hud._race_pause.pressed.emit()
	_race.hud._restart.pressed.emit()
	await _steps(3)
	_expect(not paused and _race.phase == Dispatch.Phase.RUNNING and _race.elapsed < 0.10,
		"Restart from pause resets the clock")
	await _steps(22)
	var bay: Vector3 = _race.jobs[_race.job_index].bay
	await _move_until(-0.50, func() -> bool: return _race.truck.position.z > bay.z - 0.09)
	_expect(_race.phase == Dispatch.Phase.RUNNING, "Passing through the parking bay does not finish")
	await _brake(45)
	_expect(_race.phase == Dispatch.Phase.FINISHED, "Stopped and aligned in the marked bay finishes reversing")
	_expect(_race.hud._race_again.is_visible_in_tree() and _race.hud._dispatch_exit.is_visible_in_tree()
		and not _race.hud._race_header.is_visible_in_tree(), "Results show a replay and Dispatch")


func _lift_lesson(raised: bool) -> void:
	_race.hud._dispatch_exit.pressed.emit()
	await _steps(3)
	_race.hud._lesson_buttons[2 if raised else 1].pressed.emit()
	await _steps(3)
	var job := _race.jobs[_race.job_index]
	_expect(_race.job_index == (5 if raised else 4), "Select the lift lesson")
	_expect(_race.pallet.visible and _race.controls.fork_controls, "Load and fork controls are restored")
	_race.controls.sound_enabled = false
	_race.start_or_restart()
	await _steps(35)
	if raised:
		await _lift(1.0, 72)
	await _move_until(0.26, func() -> bool: return _race.truck.position.z <= _race.pallet.position.z + 1.67)
	await _brake(36)
	await _lift(1.0, 49 if raised else 38)
	await _steps(25)
	_expect(_race.collected, "Practice pallet is physically lifted")
	await _move_until(-0.40, func() -> bool: return _race.truck.position.z >= 3.8)
	if raised:
		await _brake(35)
		await _lift(-1.0, 92)
	await _move_until(-0.52, func() -> bool: return _race.pallet.position.z >= job.bay.z - 0.13)
	await _brake(38)
	await _lift(-1.0, 55)
	await _steps(36)
	_expect(_race.phase == Dispatch.Phase.RUNNING, "A set-down still requires withdrawing the forks")
	_move(-0.46)
	await _steps(88)
	await _brake(40)
	_expect(_race.phase == Dispatch.Phase.FINISHED, "Finish the load lesson with a physical delivery")


func _check_options() -> void:
	_race.hud._dispatch_exit.pressed.emit()
	await _steps(3)
	_race.controls.sound_enabled = true
	_race.hud._sound.pressed.emit()
	_race.hud._truck.pressed.emit()
	_race.controls.camera_toggle.emit()
	await _steps(3)
	_race.queue_free()
	await process_frame
	_open_game()
	_race.select_job(0)
	await _steps(3)
	_expect(not _race.controls.sound_enabled and _race.camera_rig.in_cab and _race.truck.profile_index == 1,
		"Reload restores sound, cab mode and truck (effects %s, cab %s, truck %d)" % [
			_race.controls.sound_enabled, _race.camera_rig.in_cab, _race.truck.profile_index])
	_expect(_race.hud._sound.text == "Effects off", "Settings show the saved sound choice")


func _fork_fit_lesson() -> void:
	_race.hud._practice.pressed.emit()
	await _steps(3)
	_expect(_race.hud._lesson_buttons[3].is_visible_in_tree(), "Fork fit appears in Practice")
	_expect(_race.hud._lessons.get_global_rect().end.x <= _race.controls.size.x,
		"Four practice choices fit the landscape display")
	_race.hud._lesson_buttons[3].pressed.emit()
	await _steps(3)
	var job := _race.jobs[_race.job_index]
	_expect(job.id == "practice_fork_fit" and _race.truck.profile_index == 1 and _race.hud._truck.disabled,
		"Fork fit uses the Compact without asking the player to switch trucks")
	_race.start_or_restart()
	await _steps(30)
	_expect(_race.hud._objective.text == "Narrow the forks", "Practice guides the spacing adjustment")
	_race.controls.fork_spread = -1.0
	for i: int in 120:
		if _race.mast.half_spacing <= Dispatch.FIT_HALF_SPACING:
			break
		await physics_frame
	_race.controls.fork_spread = 0.0
	await _steps(2)
	_expect(_race.hud._objective.text == "Shift the forks right", "Narrow forks still need side shift")
	_race.controls.fork_shift = 1.0
	for i: int in 120:
		if _race.mast.side_shift >= Dispatch.FIT_OFFSET:
			break
		await physics_frame
	_race.controls.fork_shift = 0.0
	await _steps(2)
	_expect(_race.hud._objective.text == "Pick up pallet", "Both adjustments align the forks")

	await _move_until(0.26, func() -> bool: return _race.truck.position.z <= _race.pallet.position.z + 1.52)
	await _brake(35)
	await _lift(1.0, 39)
	_expect(_race.collected and _race.mast.fork_contacts(_race.pallet),
		"The shifted, narrow forks physically lift the pallet")
	var loaded_x := _race.pallet.position.x
	_race.controls.fork_shift = -1.0
	await _steps(52)
	_race.controls.fork_shift = 0.0
	_expect(_race.pallet.position.x < loaded_x - 0.035 and _race.mast.fork_contacts(_race.pallet),
		"Side shifting moves the raised pallet from %.3f m (now %.3f m, contact %s)" % [
			loaded_x, _race.pallet.position.x, _race.mast.fork_contacts(_race.pallet)])
	await _move_until(-0.46, func() -> bool: return _race.pallet.position.z >= job.bay.z - 0.15)
	await _brake(36)
	await _lift(-1.0, 40)
	await _steps(36)
	_expect(_race.phase == Dispatch.Phase.RUNNING, "Fork fit waits for the tines to clear")
	_move(-0.43)
	await _steps(85)
	await _brake(40)
	_expect(_race.phase == Dispatch.Phase.FINISHED, "Fork fit finishes after a full delivery")
	_race.select_job(0)
	await _steps(3)
	_expect(_race.truck.profile_index == 0 and not _race.hud._truck.disabled
		and _race.pallet._runner_widths == _race.pallet.STANDARD_RUNNERS,
		"Leaving practice restores the chosen truck and standard pallet")


func _check_compact_loads() -> void:
	for index: int in [0, 1]:
		_race.select_job(index)
		await _steps(3)
		var job := _race.jobs[index]
		_expect(_race.job_index == index and _race.pallet.mass == 650.0,
			"Compact is assigned a load within its 700 kg rating")
		_expect("650 kg" in _race.hud._objective.text and "Bay " + job.number in _race.hud._objective.text,
			"Compact cargo weight is visible beside the delivery bay")
		_race.start_or_restart()
		await _steps(35)
		if index == 1:
			await _lift(1.0, 72)
		await _move_until(0.66, func() -> bool: return _race.truck.position.z < _race.pallet.position.z + 3.0)
		await _move_until(0.26, func() -> bool: return _race.truck.position.z < _race.pallet.position.z + 1.53)
		await _brake(38)
		await _lift(1.0, 44 if index == 1 else 38)
		await _steps(28)
		_expect(_race.collected and _race.mast.fork_contacts(_race.pallet),
			"Compact physically lifts the %s warehouse pallet" % job.id)
		_race.hud._race_pause.pressed.emit()
		_race.hud._dispatch_exit.pressed.emit()
		await _steps(3)
		_expect(not paused and _race.phase == Dispatch.Phase.READY and _race.job_index == index,
			"Dispatch from Pause returns to the same job selection")


func _open_game() -> void:
	_race = Main.instantiate()
	_race.best_path = _best_path
	_race.options_path = _options_path
	root.add_child(_race)


func _move(value: float) -> void:
	_race.controls.drive = value
	_race.controls.brake = false


func _move_until(value: float, condition: Callable) -> void:
	_move(value)
	for i: int in 500:
		if condition.call():
			return
		await physics_frame
	_expect(false, "Travel target was not reached")


func _brake(frames: int) -> void:
	_race.controls.drive = 0.0
	_race.controls.brake = true
	await _steps(frames)


func _lift(value: float, frames: int) -> void:
	_race.controls.lift = value
	await _steps(frames)
	_race.controls.lift = 0.0


func _steps(count: int) -> void:
	for i: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
