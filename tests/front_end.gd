extends SceneTree

const Career := preload("res://scripts/career.gd")
const FrontEnd := preload("res://scripts/front_end.gd")
const Scene := preload("res://scenes/front_end.tscn")
const HUD := preload("res://scripts/job_hud.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Operator := preload("res://art/kit/operator_art.gd")
const AudioMix := preload("res://scripts/audio_mix.gd")

var _front: FrontEnd
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(800, 450)
	_front = Scene.instantiate()
	_front.options_path = "user://front-end-test-%d.cfg" % Time.get_ticks_usec()
	_front.career_path = _front.options_path + ".career"
	_front.splash_seconds = 30.0
	root.add_child(_front)
	await process_frame
	var version := str(ProjectSettings.get_setting("application/config/version"))
	_expect(version == "0.15.0" and _has_version(_front._page, version), "Splash shows the build version")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ENTER
	key.pressed = true
	root.push_input(key)
	await process_frame
	_expect(_front._screen == FrontEnd.Page.HOME, "Skip takes the splash to the main menu")
	_expect(_front._home_art.is_visible_in_tree(), "The main menu shows the loading bay")
	var radio := _front._radio
	_expect(radio._tracks.size() == 15, "The radio loads all 15 tracks")
	var previous := radio._previous
	radio._queue.clear()
	for rotation: int in 2:
		var heard := {}
		for track: int in 15:
			var next := radio._peek_next()
			_expect(next != previous and next not in heard, "Shuffle has no repeat within a rotation or at its boundary")
			radio._queue.pop_front()
			radio._previous = next
			previous = next
			heard[next] = true
	var outgoing := radio._players[radio._current]
	var incoming := radio._players[1 - radio._current]
	radio._play_next(incoming, 0.0001)
	radio._fade_left = radio.CROSSFADE
	radio._fade_length = radio.CROSSFADE
	radio._process(radio.CROSSFADE * 0.5)
	_expect(is_equal_approx(outgoing.volume_db, incoming.volume_db), "At the crossfade midpoint both tracks have equal gain")
	radio._process(radio.CROSSFADE * 0.5)
	_expect(not outgoing.playing and radio._players[radio._current] == incoming
		and is_equal_approx(db_to_linear(incoming.volume_db), radio.LEVEL), "The incoming track takes over at full radio gain")

	_press("Settings")
	_expect(not _front._home_art.is_visible_in_tree(), "Settings uses its own background")
	var settings := _items(_front._page, "HSlider")
	settings[0].value = 35
	settings[1].value = 70
	var music_bus := AudioServer.get_bus_index(AudioMix.MUSIC)
	var effects_bus := AudioServer.get_bus_index(AudioMix.EFFECTS)
	_expect(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(music_bus)), 0.35)
		and is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(effects_bus)), 0.70),
		"Music and Effects adjust separate buses")
	settings[1].value = 0
	_choose(_items(_front._page, "OptionButton")[0], 1)
	settings[0].value = 0
	_expect(not radio.enabled, "Zero mutes Music immediately")
	settings[0].value = 35
	_press("Back")
	await _check_career_slots()
	_press("Career")
	_press("Slot 2   West Yard  ·  Day 1")
	_press("Operator")
	var preview := _front._preview
	var old_mesh := preview._model
	_expect(preview._body == 0 and _shown(preview, "Hair_Short") and not _shown(preview, "Stubble"),
		"A fresh profile is the man with short hair and no extras")
	var inputs := _items(_front._page, "OptionButton")
	for index in inputs.size():
		_choose(inputs[index], 1)
	_expect(inputs.size() == Operator.CHOICES.size() and old_mesh != preview._model and preview._body == 1,
		"Each appearance option updates the seated preview")
	_expect(_shown(preview, "Hair_Cropped") and _shown(preview, "HardHat") and _shown(preview, "Glasses")
		and not _shown(preview, "Hair_Short") and not _shown(preview, "Stubble"),
		"The woman wears the chosen hair, hard hat and glasses, with no facial hair")
	_expect(not inputs[Operator.CHOICES.keys().find("facial")].is_visible_in_tree(), "Facial hair is hidden for the woman")
	var hair: MeshInstance3D = preview._model.find_child("Hair_Cropped")
	_expect(hair.get_blend_shape_value(hair.find_blend_shape_by_name("under_hat")) == 1.0, "Hair flattens under the hat")
	var shirt: MeshInstance3D = preview._model.find_child("Shirt")
	_expect(shirt.get_surface_override_material(0).albedo_color == Operator.CLOTH[1], "Workwear colour reaches the shirt")
	_expect(preview._model.find_child("Head").layers == 1 << (Operator.HEAD_LAYER - 1) and shirt.layers == 1,
		"Only the head items are on the head layer")
	var sliders := _items(_front._page, "HSlider")
	_expect(sliders.size() == Operator.FEATURES.size(), "Every feature has a slider")
	sliders[0].value = 0.6
	sliders[1].value = -0.4
	var body: MeshInstance3D = preview._model.find_child("Body")
	_expect(is_equal_approx(body.get_blend_shape_value(body.find_blend_shape_by_name("build_heavy")), 0.6)
		and is_equal_approx(hair.get_blend_shape_value(hair.find_blend_shape_by_name("face_narrow")), 0.4)
		and hair.get_blend_shape_value(hair.find_blend_shape_by_name("face_wide")) == 0.0,
		"Feature sliders drive the paired shape keys on every mesh")
	_choose(inputs[Operator.CHOICES.keys().find("body")], 0)
	_expect(preview._body == 0 and _shown(preview, "Stubble") and inputs[Operator.CHOICES.keys().find("facial")].is_visible_in_tree(),
		"The man shows the chosen facial hair")
	_choose(inputs[Operator.CHOICES.keys().find("body")], 1)
	_press("Save operator")
	var options := ConfigFile.new()
	_expect(options.load(_front.options_path) == OK, "Shared settings are saved")
	_expect(AudioMix.volume(options, "music") == 35 and not options.get_value("play", "sound"), "Volume and mute choices are saved")
	var active_path := Career.slot_path(_front.career_path, 1)
	var saved := Career.new(active_path).operator_profile({})
	_expect(Operator.read_profile(options).skin == 2 and Operator.read_profile(options).body == 0,
		"Editing the slot leaves the shared legacy appearance alone")
	for field: String in Operator.CHOICES:
		_expect(saved[field] == 1, "Saved operator choice: " + field)
	_expect(is_equal_approx(saved.build, 0.6) and is_equal_approx(saved.face, -0.4) and saved.lips == 0.0,
		"Feature sliders are saved")
	_check_old_save()

	var player := radio._players[radio._current]
	var track_before := player.stream
	_press("Continue")
	var game := _front._game
	var hud: HUD = game.hud
	_expect(hud._office.is_visible_in_tree() and hud._job_board.is_visible_in_tree()
		and hud._lobby_summary.text == "Day 1   ·   Cash C$0" and not hud._career_panel.is_visible_in_tree()
		and not hud._clock.is_visible_in_tree() and not hud._action.is_visible_in_tree(),
		"Dispatch opens on the office, with the job offers hidden")
	hud._dealer.pressed.emit()
	_expect(hud._dealer_panel.is_visible_in_tree() and not hud._career_panel.is_visible_in_tree(),
		"Dealer opens from Dispatch")
	game._android_back()
	_expect(hud._job_board.text == "Job board", "Back from the dealer returns to Dispatch")
	root.push_input(key)
	_expect(hud._career_panel.is_visible_in_tree() and hud._action.is_visible_in_tree()
		and hud._site_plan.is_visible_in_tree(), "Job board shows the offers, plan and Start shift")
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	_expect(not hud._career_panel.is_visible_in_tree(), "Escape from the job board hides the offers")
	hud._job_board.pressed.emit()
	var operator: Operator = game.truck.get_node("TruckArt/Operator")
	var vest: MeshInstance3D = operator._model.find_child("Vest")
	_expect(operator._body == 1 and operator._model.find_child("Shirt").get_surface_override_material(0).albedo_color == Operator.CLOTH[1]
		and vest.get_surface_override_material(0).albedo_color == Operator.VEST[1], "The saved operator sits in the player truck")
	_expect(operator._seat == game.truck.profile_index and _hands_on_controls(operator),
		"The operator's hands are on the truck's wheel and controls")
	_expect(game.job_index == HUD.PAID_SHIFT and game._radio == radio and not game.controls.sound_enabled,
		"Career opens with the selected settings and shared radio")
	_expect(game.camera_rig.in_cab and not game.camera_rig.camera.get_cull_mask_value(Operator.HEAD_LAYER),
		"The driver head cannot block the cab view")
	game.camera_rig.set_cab_view(false)
	_expect(game.camera_rig.camera.get_cull_mask_value(Operator.HEAD_LAYER), "Chase view shows the driver head")
	game.hud._action.pressed.emit()
	await _steps(6)
	_expect(game.phase == Dispatch.Phase.RUNNING, "Contract starts from its Dispatch screen")
	_expect(not hud._office.is_visible_in_tree(), "The office background clears once the shift starts")
	_expect(player.playing and player.stream == track_before and player.bus == AudioMix.MUSIC,
		"The same track keeps playing from the menu through Dispatch into the shift")
	radio.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_expect(player.stream_paused and AudioServer.is_bus_mute(effects_bus), "Focus loss pauses music and silences worksite audio")
	radio.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	radio.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_expect(player.stream_paused, "Returning focus while backgrounded does not resume music")
	radio.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_expect(not player.stream_paused and not AudioServer.is_bus_mute(effects_bus) and player.stream == track_before,
		"Music resumes the same track and effects return")
	game.hud.pause_pressed.emit()
	_expect(paused, "The application shell preserves in-game Pause")
	game.hud.clock_out_pressed.emit()
	await _steps(5)
	game.hud._dispatch_exit.pressed.emit()
	await _steps(5)
	_expect(hud._office.is_visible_in_tree() and not hud._career_panel.is_visible_in_tree(),
		"Next day returns to the office with the job board closed")
	await _return_from_dispatch()
	_press("Career")
	_press("Slot 2   West Yard  ·  Day 2")
	_expect(_front._slot_career.operator_profile({}).body == 1 and _front._slot_career.day() == 2
		and Career.slot_summary(_front.career_path).day == 7, "Settlement keeps the selected slot name and appearance")
	_press("Back")
	_press("Back")

	for mode: String in ["Practice", "Time trials"]:
		_press(mode)
		game = _front._game
		var expected: int = HUD.FIRST_LESSON if mode == "Practice" else 0
		_expect(game.job_index == expected and game.hud._main_menu.visible and not game.hud._dispatch.visible,
			"Main menu opens " + mode)
		game.select_job(HUD.PAID_SHIFT)
		await _steps(4)
		_expect(game.job_index == expected, "The selected mode owns its course picker")
		await _return_from_dispatch()
	_expect(_front._radio == radio and radio.enabled, "Music settings remain applied across modes")
	radio.set_process(false)
	for audio: AudioStreamPlayer in radio._players:
		audio.stop()
		audio.stream = null
	track_before = null
	# Fixed-fps frames can finish before the audio thread clears stopped streams.
	await process_frame
	OS.delay_msec(50)
	DirAccess.remove_absolute(_front.options_path)
	for slot: int in Career.SLOT_COUNT:
		var path := Career.slot_path(_front.career_path, slot)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	_front.queue_free()
	await process_frame
	if _failures == 0:
		print("Front end passed: launch, all modes, settings, shared radio and saved seated operator.")
	quit(mini(_failures, 1))


func _check_career_slots() -> void:
	var buttons := _items(_front._page, "Button")
	_expect(buttons[0].text == "Career" and buttons.all(func(button: Button) -> bool: return button.text != "Operator"),
		"Career is first on Main menu and operator editing is inside it")
	var legacy := Career.new(_front.career_path)
	var state := legacy._state.duplicate(true)
	state.day = 7
	state.cash = 2400
	legacy._new_board(state)
	_expect(legacy._commit(state) == OK, "Prepare a single-slot career from an older version")
	_front._options.set_value("operator", "skin", 2)
	_front._save_options()
	_press("Career")
	_expect(_items(_front._page, "Button").size() == 4, "Career menu offers three slots and Back")
	_press("Slot 1   Career  ·  Day 7")
	_press("Continue")
	var game := _front._game
	_expect(game.career.day() == 7 and game.career.cash() == 2400
		and game.career.operator_profile({}).skin == 2,
		"The original career and legacy operator move into the first slot")
	await _return_from_dispatch()
	_press("Career")
	_press("Slot 2   Empty slot")
	_set_career_name("Night Shift")
	_press("Rename")
	_set_career_name("  West Yard  ")
	_press("Back")
	_press("Slot 3   Empty slot")
	_set_career_name("East Yard")
	_press("Delete career")
	_press("Cancel")
	var path := Career.slot_path(_front.career_path, 2)
	_expect(Career.slot_summary(path).name == "East Yard", "Cancelling delete leaves the slot intact")
	_press("Delete career")
	_press("Delete permanently")
	_expect(not FileAccess.file_exists(path) and Career.slot_summary(_front.career_path).day == 7
		and Career.slot_summary(Career.slot_path(_front.career_path, 1)).name == "West Yard",
		"Deleting a career only clears that slot")
	_press("Slot 3   Empty slot")
	_set_career_name("North Yard")
	_expect(_front._slot_career.day() == 1 and _front._slot_career.operator_profile({}).skin == 0,
		"Reusing a slot starts with fresh progress and a default operator")
	_press("Back")
	_press("Back")


func _set_career_name(value: String) -> void:
	var field: LineEdit = _items(_front._page, "LineEdit")[0]
	field.text = value
	field.text_submitted.emit(value)


## A save from before the body choice and feature sliders keeps its looks.
func _check_old_save() -> void:
	var old := ConfigFile.new()
	for field: String in ["skin", "style", "hair", "workwear", "vest"]:
		old.set_value("operator", field, {"skin": 2, "style": 3, "hair": 1, "workwear": 2, "vest": 1}[field])
	var profile := Operator.read_profile(old)
	_expect(profile.skin == 2 and profile.style == 3 and profile.hair == 1 and profile.workwear == 2 and profile.vest == 1
		and profile.body == 0 and profile.facial == 0 and profile.headwear == 0 and profile.glasses == 0
		and profile.build == 0.0 and profile.nose == 0.0, "An old save keeps its choices and gets plain defaults")
	var operator := Operator.new()
	root.add_child(operator)
	operator.dress(profile)
	_expect(operator._body == 0 and _shown(operator, "Hair_Shaved") and not _shown(operator, "HardHat")
		and operator._model.find_child("Head").get_surface_override_material(0).albedo_color == Operator.SKIN[2],
		"An old save dresses the man with its hair and skin")
	for body: int in 2:
		profile.body = body
		operator.dress(profile)
		for truck: int in Operator.SEATS:
			operator.seat(truck)
			_expect(_hands_on_controls(operator), "Hands reach the controls in truck %d, body %d" % [truck, body])
	operator.free()


func _shown(operator: Operator, item: String) -> bool:
	return operator._model.find_child(item) != null


## Palms within reach of the wheel grip and the right-hand control for the operator's seat.
func _hands_on_controls(operator: Operator) -> bool:
	var cab: Dictionary = Operator.SEATS[operator._seat]
	var wheel: Array = cab.wheel
	var control: Array = cab.control
	var targets := [operator._wheel_grip(wheel[0], wheel[1], wheel[2], wheel[3])[0], control[0] + control[1] * 0.04]
	for index in 2:
		var side := "_l" if index == 0 else "_r"
		var skeleton := operator._skeleton
		var wrist := operator._global(skeleton.find_bone("hand" + side)).origin
		var knuckle := operator._global(skeleton.find_bone("middle_01" + side)).origin
		if wrist.lerp(knuckle, 0.7).distance_to(targets[index]) > 0.06:
			return false
	return true


func _return_from_dispatch() -> void:
	_front._game.hud._main_menu.pressed.emit()
	await process_frame
	await process_frame
	_expect(_front._screen == FrontEnd.Page.HOME and _front._game == null, "Dispatch returns to Main menu")


func _press(title: String) -> void:
	for button: Button in _items(_front._page, "Button"):
		if button.text == title:
			button.pressed.emit()
			return
	_expect(false, "Menu button is present: " + title)


func _choose(button: OptionButton, index: int) -> void:
	button.select(index)
	button.item_selected.emit(index)


func _items(node: Node, type: String) -> Array[Node]:
	return node.find_children("*", type, true, false)


func _has_version(node: Node, version: String) -> bool:
	for label: Label in _items(node, "Label"):
		if label.text == version:
			return true
	return false


func _steps(count: int) -> void:
	for step in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
