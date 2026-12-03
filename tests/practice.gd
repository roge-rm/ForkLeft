extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Dispatch := preload("res://scripts/dispatch.gd")
const JobHUD := preload("res://scripts/job_hud.gd")
const Hints := preload("res://scripts/shift_hints.gd")
const Truck := preload("res://scripts/truck.gd")
const Pallet := preload("res://scripts/pallet.gd")
const Delivery := preload("res://scripts/delivery.gd")
## Where the stills go: FORKLEFT_STILLS if set, otherwise build/stills.
var STILLS: String = OS.get_environment("FORKLEFT_STILLS").path_join("") if OS.has_environment("FORKLEFT_STILLS") \
	else ProjectSettings.globalize_path("res://build/stills/")
## The lesson each hint links to, by job id.
const HINT_LESSONS := {"drive_lock": "practice_drive_lock", "side_shift": "practice_fork_fit",
	"stamp": "practice_stamp", "reach": "practice_reach", "locks": "practice_locks", "raised": "practice_raised"}

var _race: Dispatch
var _failures := 0
var _best_path := "user://test-practice-times-%d.cfg" % Time.get_ticks_usec()
var _options_path := _best_path + ".options"
## Lesson prompts in the order they showed, each with the control it highlighted.
var _prompts: Array[Array] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if "--lessons" in OS.get_cmdline_user_args():
		_open_game()
		root.size = Vector2i(800, 450)
		await _new_lessons()
		DirAccess.remove_absolute(_best_path)
		DirAccess.remove_absolute(_options_path)
		if _failures == 0:
			print("New lessons passed: drive lock, reach, trailer stamp, container locks and hint links.")
		quit(mini(_failures, 1))
		return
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
	root.size = Vector2i(800, 450)
	await _new_lessons()
	DirAccess.remove_absolute(_best_path)
	DirAccess.remove_absolute(_options_path)
	if _failures == 0:
		print("Practice passed: physical lessons, pause and restart, options, bests, Compact warehouse loads and the four mechanic lessons.")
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


## The four lessons for career mechanics, each driven step by step, and the hint links to them.
func _new_lessons() -> void:
	if _race.phase != Dispatch.Phase.READY:
		_race.hud._dispatch_exit.pressed.emit()
		await _steps(3)
	_race.select_truck(0)
	_race.hud._practice.pressed.emit()
	await _steps(3)
	_check_lesson_menu()
	await _still("menu")
	physics_frame.connect(_watch_prompts)
	await _drive_lock_lesson()
	await _keyboard_drive_lock()
	await _reach_lesson()
	await _stamp_lesson()
	await _stamp_recovery()
	await _locks_lesson()
	physics_frame.disconnect(_watch_prompts)
	_race.hud._dispatch_exit.pressed.emit()
	await _steps(3)


func _check_lesson_menu() -> void:
	var hud = _race.hud
	_expect(hud._lesson_buttons.size() == 8 and hud._lesson_buttons.all(func(button: Button) -> bool:
		return button.is_visible_in_tree()), "Practice shows eight lessons")
	var view := root.get_visible_rect()
	var menu: Rect2 = hud._lessons.get_global_rect()
	_expect(view.encloses(menu) and view.encloses(hud._action.get_global_rect()),
		"Practice menu fits the %s screen: lessons %s, Start %s" % [view.size, menu, hud._action.get_global_rect()])
	for button: Button in hud._lesson_buttons:
		_expect(button.get_combined_minimum_size().x <= button.size.x + 0.5,
			"%s fits its button (%.0f of %.0f px)" % [button.text, button.get_combined_minimum_size().x, button.size.x])
	for key: String in Hints.HINTS:
		var lesson := Hints.lesson(key)
		if lesson.is_empty():
			continue
		var slot: int = JobHUD.LESSON_LABELS.find(lesson)
		_expect(slot >= 0 and _race.jobs[JobHUD.LESSON_INDICES[slot]].id == HINT_LESSONS.get(key, ""),
			"The %s hint links to a real lesson: %s" % [key, lesson])
		hud.show_practise(lesson)
		var label: String = "Main menu › Practice › " + lesson
		_expect(hud._practise.text == "Practise: " + lesson
			and hud._practise.get_theme_font("font").get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1,
				hud._practise.get_theme_font_size("font_size")).x < view.size.x * 0.6,
			"Pause names the %s lesson in a line that fits" % lesson)
	for key: String in ["drive_lock", "reach", "stamp", "locks"]:
		_expect(not Hints.lesson(key).is_empty(), "The %s hint has a lesson" % key)
	hud.show_practise("")


## Opens lesson button `slot` and checks it uses `profile`.
func _open_lesson(slot: int, id: String, profile: int) -> Dictionary:
	_race.hud._lesson_buttons[slot].pressed.emit()
	await _steps(3)
	var job := _race.jobs[_race.job_index]
	_expect(job.id == id and _race.job_index == JobHUD.LESSON_INDICES[slot] and _race.phase == Dispatch.Phase.READY
		and _race.truck.profile_index == profile and _race.hud._lessons.visible,
		"%s opens with the %s (job %s, truck %d)" % [id, Truck.PROFILES[profile].name, job.id, _race.truck.profile_index])
	_expect(_race.hud._truck.disabled == (profile != 0), "%s truck choice is %s" % [id, "fixed" if profile != 0 else "free"])
	await _still(id.trim_prefix("practice_") + "-ready")
	_prompts.clear()
	_race.camera_rig.set_cab_view(false)
	_race.start_or_restart()
	await _steps(30)
	return job


## Checks `expected` showed in order among the recorded prompts and the lesson finished.
func _expect_steps(id: String, expected: Array) -> void:
	var seen: Array = _prompts.map(func(entry: Array) -> String: return entry[0])
	var at := 0
	for prompt: String in seen:
		if at < expected.size() and prompt == expected[at]:
			at += 1
	_expect(at == expected.size() and _race.phase == Dispatch.Phase.FINISHED
		and _race.hud._objective.text == "Practice complete",
		"%s steps through %s (reached %d, phase %d): saw %s" % [id, expected, at, _race.phase, seen])
	await _still(id.trim_prefix("practice_") + "-done")


func _watch_prompts() -> void:
	if _race.phase != Dispatch.Phase.RUNNING and _race.phase != Dispatch.Phase.FINISHED:
		return
	var entry := [_race.hud._objective.text, _race.controls.highlight]
	if _prompts.is_empty() or _prompts.back() != entry:
		_prompts.append(entry)


func _saw(prompt: String, control: String) -> bool:
	return _prompts.any(func(entry: Array) -> bool: return entry[0] == prompt and entry[1] == control)


func _drive_lock_lesson() -> void:
	var job: Dictionary = await _open_lesson(4, "practice_drive_lock", 0)
	var controls = _race.controls
	_expect(not _race.pallet.visible and not controls.fork_controls, "Drive lock runs without a load")
	var drive: Rect2 = controls._regions.drive
	var at := drive.get_center()
	_touch(3, at, true)
	at.y = drive.position.y + drive.size.y * 0.22
	_drag(3, at)
	await _steps(20)
	_drag(3, Vector2(drive.end.x + 4, at.y))
	_drag(3, Vector2(drive.end.x + 40, at.y))
	_touch(3, Vector2(drive.end.x + 40, at.y), false)
	await _steps(3)
	_expect(controls.drive_locked() and controls.drive > 0.3, "A slide off the stick locks the speed (drive %.2f)" % controls.drive)
	await _still("drive_lock-locked", 40)
	for i: int in 400:
		if _race.truck.position.z < -1.6:
			break
		await physics_frame
	_expect(_race.truck.linear_velocity.length() > 0.8, "The locked truck keeps driving with no hand on the stick")
	var brake: Rect2 = controls._regions.brake
	_touch(4, brake.get_center(), true)
	await _steps(30)
	_touch(4, brake.get_center(), false)
	_expect(not controls.drive_locked(), "Brake lets the lock go")
	var bay: Vector3 = job.bay
	await _move_until(0.24, func() -> bool: return _race.truck.position.z <= bay.z + 0.05)
	await _brake(40)
	_race.controls.brake = false
	_expect(_saw(_race._with_key("Slide from Brake to the right to park", "P"), "brake"), "Parked in the bay, the lesson asks for the parking brake")
	_touch(5, brake.get_center(), true)
	_drag(5, Vector2(brake.end.x + 20, brake.get_center().y))
	_drag(5, Vector2(brake.end.x + 60, brake.get_center().y))
	_touch(5, Vector2(brake.end.x + 60, brake.get_center().y), false)
	await _steps(40)
	_expect(controls.parking_brake, "A slide off Brake sets the parking brake")
	await _expect_steps(job.id, [_race._with_key("Drive, then slide off the side of the stick", "H"), _race._with_key("Speed locked. Tap Brake to let go", "Space"),
		"Park in Bay 05", _race._with_key("Slide from Brake to the right to park", "P")])
	_expect(_saw(_race._with_key("Drive, then slide off the side of the stick", "H"), "drive") and _saw(_race._with_key("Speed locked. Tap Brake to let go", "Space"), "brake"),
		"Drive lock highlights the stick, then Brake")
	controls.parking_brake = false
	_race.hud._dispatch_exit.pressed.emit()
	await _steps(3)


## On a keyboard H holds the speed W set and Space lets it go.
func _keyboard_drive_lock() -> void:
	await _open_lesson(4, "practice_drive_lock", 0)
	var controls = _race.controls
	_key(KEY_W, true)
	await _steps(30)
	_key(KEY_H, true)
	_key(KEY_H, false)
	_key(KEY_W, false)
	await _steps(20)
	_expect(controls.drive_locked() and controls.drive > 0.9 and _race._lesson_step == 1,
		"H locks the speed and passes the first drive lock step (drive %.2f)" % controls.drive)
	_key(KEY_SPACE, true)
	_key(KEY_SPACE, false)
	await _steps(3)
	_expect(not controls.drive_locked() and _race._lesson_step == 2, "Space lets the key lock go")
	_key(KEY_W, true)
	await _steps(10)
	_key(KEY_H, true)
	_key(KEY_H, false)
	_key(KEY_S, true)
	await _steps(2)
	_expect(not controls.drive_locked(), "A fresh press of S lets the key lock go")
	_key(KEY_S, false)
	_key(KEY_W, false)
	await _brake(30)
	_race.hud._dispatch_exit.pressed.emit()
	await _steps(3)


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	_race.controls._input(event)


## Up to F2's top shelf with the Reach truck, mast out under the pallet, back in, and down to the bay.
func _reach_lesson() -> void:
	var job: Dictionary = await _open_lesson(5, "practice_reach", Truck.REACH)
	var controls = _race.controls
	var mast = _race.mast
	var load: Pallet = _race.pallet
	var pickup: Vector3 = job.pickup
	var bay: Vector3 = job.bay
	_expect(load.cargo_kind == "wrapped" and load.position.distance_to(pickup) < 0.05, "Reach lesson loads F2's top pallet")
	controls.lift = 1.0
	await _drive_lane(0.8, pickup.x, func() -> bool:
		if mast.tine_tips()[0].y > pickup.y - 0.25:
			controls.lift = 0.0
		return _race.truck.position.z < -6.5)
	await _lift_until(0.5, func() -> bool: return mast.tine_tips()[0].y >= pickup.y + 0.069)
	await _drive_lane(0.3, pickup.x, func() -> bool: return mast.tine_tips()[0].z < pickup.z + 0.75, 900)
	await _brake(36)
	controls.reach = 1.0
	await _steps(60)
	await _still("reach-slide")
	await _steps(67)
	controls.reach = 0.0
	await _lift_until(0.5, func() -> bool: return load.position.y > pickup.y + 0.12, 120)
	await _steps(2)
	_expect(_race.collected, "Reach lesson lifts the top pallet")
	controls.reach = -1.0
	await _steps(127)
	controls.reach = 0.0
	await _drive_lane(-0.4, pickup.x, func() -> bool: return _race.truck.position.z > -8.6)
	controls.lift = -1.0
	await _drive_lane(-0.6, pickup.x, func() -> bool: return load.position.z > bay.z + 0.5)
	await _brake(36)
	controls.reach = 1.0
	await _lift_until(-1.0, func() -> bool: return load.position.y < 0.004 and mast.height < 0.03, 600)
	controls.reach = 0.0
	await _steps(20)
	await _drive_lane(-0.4, pickup.x, func() -> bool: return mast.pallet_is_clear(load), 200)
	await _brake(40)
	await _expect_steps(job.id, ["Lift the forks to 4.17 m", "Drive up to the rack and stop",
		"Push the fork pad up to slide the mast out", "Lift the pallet off the shelf",
		"Pull the fork pad down to bring the mast back", "Back out of the rack", "Lower the load as you go",
		"Deliver to Bay F2"])
	_expect(_saw("Push the fork pad up to slide the mast out", "attachment"), "Reach lesson highlights the fork pad")
	_race.hud._dispatch_exit.pressed.emit()
	await _steps(3)


## Load T1 with the Stand-up, turn round, back into Check-in, park and stamp.
func _stamp_lesson() -> void:
	var job: Dictionary = await _open_lesson(6, "practice_stamp", Truck.STAND_UP)
	var controls = _race.controls
	var mast = _race.mast
	var truck = _race.truck
	var load: Pallet = _race.pallet
	var pickup: Vector3 = job.pickup
	var bay: Vector3 = job.bay
	_expect(truck.global_basis.z.z < -0.99 and not _race._can_stamp(), "Stamp lesson starts facing the dock")
	var pickup_z: float = pickup.z + mast.position.z - 0.54
	controls.drive = 0.15
	await _until(func() -> bool: return truck.position.z >= pickup_z, 400)
	await _brake(24)
	await _lift(0.60, 65)
	_expect(_race.collected, "Stamp lesson pallet is lifted")
	controls.brake = false
	controls.drive = 0.35
	await _until(func() -> bool: return load.position.z >= bay.z - 0.20, 910)
	await _brake(30)
	await _lift(-0.5, 72)
	controls.brake = false
	controls.drive = -0.32
	await _until(func() -> bool: return truck.position.z < 10.1, 740)
	await _brake(35)
	await _still("stamp-loaded")
	_expect(_race._stamp_pending() and not _race._can_stamp(), "A set-down waits for its stamp at Check-in")
	controls.brake = false
	controls.drive = -0.38
	await _until(func() -> bool: return truck.position.z < 5.95, 370)
	controls.drive = -0.18
	controls.steer = 1.0
	await _until(func() -> bool: return truck.global_basis.z.z > 0.998, 1550)
	controls.steer = 0.0
	await _until(func() -> bool: return truck.position.z > 8.14, 620)
	await _brake(60)
	controls.brake = false
	_expect(not _race._can_stamp(), "The stamp waits for the parking brake")
	var brake: Rect2 = controls._regions.brake
	_touch(5, brake.get_center(), true)
	_drag(5, Vector2(brake.end.x + 20, brake.get_center().y))
	_drag(5, Vector2(brake.end.x + 60, brake.get_center().y))
	_touch(5, Vector2(brake.end.x + 60, brake.get_center().y), false)
	await _steps(3)
	_expect(controls.parking_brake and _race.hud._dock_stamp.is_visible_in_tree() and _race._can_stamp(),
		"Parked in Check-in, Stamp manifest shows (truck %s)" % truck.position)
	await _still("stamp-check-in")
	_race.hud._dock_stamp.pressed.emit()
	await _steps(3)
	_expect(_race.camera_rig.operator_off_truck and not controls.driving_enabled, "The operator walks to the desk")
	await _still("stamp-desk", 40)
	await _until(func() -> bool: return false, 200)
	await _expect_steps(job.id, ["Pick up pallet", "Deliver to Bay T1", "Back into Check-in",
		_race._with_key("Slide from Brake to the right to park", "P"), "Tap Stamp manifest", "Manifest stamped"])
	controls.parking_brake = false
	_race.hud._dispatch_exit.pressed.emit()
	await _steps(3)


## A recovery during the stamp puts the operator back on the truck.
func _stamp_recovery() -> void:
	var job: Dictionary = await _open_lesson(6, "practice_stamp", Truck.STAND_UP)
	var controls = _race.controls
	_race._reset_body(_race.pallet, job.bay + Vector3.UP * 0.05, false)
	_race.collected = true
	Delivery.reset_body(_race.truck, Vector3(-7.08, 0.38, 8.45), false)
	controls.drive = 0.0
	controls.brake = true
	controls.parking_brake = true
	await _until(func() -> bool: return _race._can_stamp(), 240)
	_race.hud._dock_stamp.pressed.emit()
	await _steps(3)
	_expect(_race.camera_rig.operator_off_truck, "The operator walks to the desk before the recovery (pending %s, parked %s)"
		% [_race._stamp_pending(), _race._dock_parked()])
	_race._recover("Load lost")
	await _steps(3)
	_expect(not _race.camera_rig.operator_off_truck and _race._dock_stamp < 0
		and _race._operator.get_parent() == _race.truck.get_node("TruckArt"),
		"A recovery during the stamp puts the operator back on the truck")
	controls.parking_brake = false
	controls.brake = false
	_race.hud._dispatch_exit.pressed.emit()
	await _steps(3)


## Lock on to the empty with the Handler, stack it on S1 and open the locks.
func _locks_lesson() -> void:
	var job: Dictionary = await _open_lesson(7, "practice_locks", Truck.HANDLER)
	var controls = _race.controls
	var mast = _race.mast
	var load: Pallet = _race.pallet
	var pickup: Vector3 = job.pickup
	var bay: Vector3 = job.bay
	_expect(load.cargo_kind == "container" and controls.fork_controls, "Locks lesson loads the empty container")
	controls.lift = 1.0
	await _drive_lane(0.5, pickup.x, func() -> bool:
		if mast.height > Pallet.CONTAINER_SIZE.y - 0.06:
			controls.lift = 0.0
		return _race.truck.position.z < pickup.z + 3.80)
	await _brake(36)
	controls.lift = 0.0
	await _steps(10)
	_expect(_race.hud._objective.text == "Tap Locks" and controls.highlight == "locks",
		"Lined up, the lesson asks for Locks (%s)" % _race.hud._objective.text)
	await _still("locks-ready")
	_tap_locks()
	await _steps(4)
	_expect(load.container_locked, "Locks lesson locks on")
	controls.lift = 1.0
	await _drive_lane(0.8, pickup.x, func() -> bool:
		if load.position.y > Pallet.CONTAINER_SIZE.y + 0.25:
			controls.lift = 0.0
		return load.position.z < bay.z + 4.0)
	await _drive_lane(0.3, pickup.x, func() -> bool:
		if load.position.y > Pallet.CONTAINER_SIZE.y + 0.25:
			controls.lift = 0.0
		return load.position.z < bay.z + 0.08)
	controls.lift = 0.0
	await _brake(36)
	await _lift_until(-0.6, func() -> bool: return load.position.y < bay.y + 0.01, 300)
	await _steps(30)
	_tap_locks()
	await _steps(40)
	await _expect_steps(job.id, ["Lift the spreader to the container top", "Line up over the container and stop",
		"Tap Locks", "Lift it clear", "Stack on S1", "Lower it onto S1", "Tap Locks to let go"])
	_race.hud._dispatch_exit.pressed.emit()
	await _steps(3)


func _touch(index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	_race.controls._input(event)


func _drag(index: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	_race.controls._input(event)


func _tap_locks() -> void:
	_touch(17, _race.controls._regions.locks.get_center(), true)
	_touch(17, _race.controls._regions.locks.get_center(), false)
	_race.controls.brake = true


## Steers toward `lane_x` while driving along -Z, forward or in reverse, for a truck facing -Z.
func _drive_lane(throttle: float, lane_x: float, reached: Callable, limit := 1800) -> void:
	var truck = _race.truck
	for step: int in limit:
		if reached.call() or _race.phase != Dispatch.Phase.RUNNING:
			_race.controls.steer = 0.0
			return
		_move(throttle)
		var error: float = lane_x - truck.position.x
		var aim := clampf(error * 0.5, -0.4, 0.4)
		var steer: float = (aim - truck.rotation.y) * 2.2 if throttle < 0.0 else (truck.rotation.y + aim) * 2.2
		_race.controls.steer = clampf(steer, -1.0, 1.0)
		await physics_frame
	_race.controls.steer = 0.0
	_expect(false, "Lane drive timed out, truck %s, load %s" % [truck.position, _race.pallet.position])


func _lift_until(direction: float, reached: Callable, limit := 600) -> void:
	_race.controls.lift = direction
	for step: int in limit:
		if reached.call():
			break
		await physics_frame
	_race.controls.lift = 0.0


func _until(reached: Callable, frames: int) -> void:
	for frame: int in frames:
		if reached.call() or _race.phase != Dispatch.Phase.RUNNING:
			break
		await physics_frame


func _still(label: String, frames := 0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await _steps(frames)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(STILLS)
	var image := root.get_texture().get_image()
	_expect(image.save_png(STILLS + "m8-lesson-" + label + ".png") == OK, "Saved still " + label)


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
