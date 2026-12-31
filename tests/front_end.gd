extends SceneTree

const Career := preload("res://scripts/career.gd")
const FrontEnd := preload("res://scripts/front_end.gd")
const Scene := preload("res://scenes/front_end.tscn")
const HUD := preload("res://scripts/job_hud.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Operator := preload("res://art/kit/operator_art.gd")
const AudioMix := preload("res://scripts/audio_mix.gd")
const Truck := preload("res://scripts/truck.gd")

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
	_expect(not version.is_empty() and _has_version(_front._page, version), "Splash shows the build version")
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
	var call_card := Control.new()
	radio.add_child(call_card)
	radio.follow_call(call_card)
	radio._process(0.25)
	_expect(db_to_linear(incoming.volume_db) < radio.LEVEL, "Music fades under crew calls")
	call_card.free()
	radio._process(0.5)
	_expect(is_equal_approx(db_to_linear(incoming.volume_db), radio.LEVEL), "Music returns when a call ends")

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
	_press("Daily work")
	var game := _front._game
	var hud: HUD = game.hud
	await _complete_orientation(game)
	game._android_back()
	_expect(hud._office.is_visible_in_tree() and hud._job_board.is_visible_in_tree()
		and hud._lobby_summary.text == "Day 1   ·   Cash C$150" and not hud._career_panel.is_visible_in_tree()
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
	await _skip_and_clock_out()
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


## A new career offers Orientation as its only card. Every step waits for scripted keyboard input.
func _complete_orientation(game: Dispatch) -> void:
	var hud: HUD = game.hud
	var career: Career = game.career
	_expect(career.orientation_pending() and hud._orientation_card.is_visible_in_tree()
		and not hud._job_board.is_visible_in_tree(), "A new career opens on the Orientation card")
	var seed_before: int = career._state.board_seed
	var offers_before := career.offers().duplicate()
	hud._start_orientation.pressed.emit()
	await _steps(6)
	_expect(game.phase == Dispatch.Phase.RUNNING and game._orientation != null
		and game.truck.profile_index == Truck.STARTER and hud._prompt_panel.is_visible_in_tree()
		and hud._prompt_text.text == "Steer left and right" and game.controls.highlight == "steer",
		"Orientation starts in the Mini Electric with the first step and its control outlined")
	var steps := game._orientation
	await _hold(KEY_A, 8)
	await _hold(KEY_D, 8)
	_expect(steps.step == 1 and game.controls.highlight == "drive", "Steering both ways passes step 1")
	await _hold_until(KEY_W, func() -> bool: return steps.step == 2, 300)
	await _hold_until(KEY_S, func() -> bool: return steps.step == 3, 300)
	_expect(game.controls.highlight == "brake", "Brake is outlined to stop")
	await _hold_until(KEY_SPACE, func() -> bool: return steps.step == 4, 300)
	await _hold(KEY_P, 2)
	await _steps(10)
	_expect(steps.step == 4 and game.controls.parking_brake, "Parking alone does not pass the park step")
	await _hold(KEY_P, 2)
	await _steps(2)
	_expect(steps.step == 5 and game.controls.highlight == "lift", "Park and release passes step 5")
	await _hold_until(KEY_Q, func() -> bool: return steps.step == 6, 120)
	_expect(game.controls.highlight == "tilt", "Tilt is outlined next")
	await _hold_until(KEY_F, func() -> bool: return steps.step == 7, 60)
	await _approach(game, func() -> bool: return steps.step == 8, 1.0, 900)
	await _hold(KEY_SPACE, 30)
	await _hold_until(KEY_E, func() -> bool: return steps.step == 9, 120)
	await _hold(KEY_E, 10)
	_expect(game.shift.loads[0].tine_truck == game.truck, "The pallet rides on the forks")
	await _approach(game, func() -> bool: return steps.step == 10, 1.2, 900)
	await _hold(KEY_SPACE, 40)
	_expect(steps.step == 10 and hud._prompt_text.text == "Lower it and back away", "The pallet reaches the bay")
	await _hold(KEY_Q, 50)
	await _hold_until(KEY_S, func() -> bool: return game.phase == Dispatch.Phase.FINISHED, 400)
	await _steps(4)
	_expect(game.phase == Dispatch.Phase.FINISHED and steps.done() and game.shift.invoice.net == 150
		and hud._objective.text == "Orientation invoice" and "Flat pay  C$150" in hud._clock.text
		and "Cash  C$150" in hud._clock.text and hud._dispatch_exit.text == "Dispatch",
		"Orientation ends on a C$150 invoice, got %s" % hud._clock.text)
	_expect(career.cash() == 150 and career.day() == 1 and career._state.board_seed == seed_before
		and career.offers() == offers_before and career._state.receipts.is_empty() and not career.orientation_pending()
		and career.standing("Cedar Wholesale") == 2, "Orientation keeps Day 1, its board and seed and adds no receipt")
	hud._dispatch_exit.pressed.emit()
	await _steps(5)
	_expect(game.phase == Dispatch.Phase.READY and game._orientation == null and hud._career_panel.is_visible_in_tree()
		and game._contract_id in offers_before and not hud._orientation_card.is_visible_in_tree(),
		"Dispatch returns to the normal Day 1 board, phase %d, page %d, contract %s" % [game.phase,
			hud._career_page, game._contract_id])


## Skip shows the normal board, and clocking out of a started Orientation ends it with no pay.
func _skip_and_clock_out() -> void:
	_press("Career")
	_press("Slot 3   North Yard  ·  Day 1")
	_press("Daily work")
	var game := _front._game
	var hud: HUD = game.hud
	_expect(hud._orientation_card.is_visible_in_tree(), "Another new career offers Orientation")
	hud._skip_orientation.pressed.emit()
	await _steps(3)
	_expect(not game.career.orientation_pending() and hud._career_panel.is_visible_in_tree()
		and not hud._orientation_card.is_visible_in_tree() and game.career.cash() == 0 and game.career.day() == 1
		and hud._contract_buttons[0].visible, "Skip marks Orientation done and shows the Day 1 board")
	var odd_minutes := 0
	for slot: int in hud._offer_ids.size():
		var deadline := float(game.career.contract_for(hud._offer_ids[slot]).deadline)
		var terms: String = (hud._contract_buttons[slot].get_node("Lines/Terms") as Label).text
		var shown := "%d:%02d min" % [roundi(deadline) / 60, roundi(deadline) % 60] if roundi(deadline) % 60 != 0 \
			else "%d min" % (roundi(deadline) / 60)
		odd_minutes += 1 if roundi(deadline) % 60 != 0 else 0
		_expect(shown in terms, "Day 1 card shows its %.0f s deadline as %s, got %s" % [deadline, shown, terms])
	print("Day 1 board has %d offers, %d with part minutes." % [hud._offer_ids.size(), odd_minutes])
	hud._job_board.pressed.emit()
	await _steps(2)
	_expect(hud._clients_button.is_visible_in_tree() and hud._message_card.is_visible_in_tree(),
		"The Dispatch office has a Clients button and today's message")
	hud._clients_button.pressed.emit()
	await _steps(3)
	var viewport := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	_expect(hud._clients_panel.is_visible_in_tree() and not hud._career_panel.is_visible_in_tree()
		and hud._client_rows.get_child_count() == game.career.clients().size()
		and hud._message_rows.get_child_count() == game.career.messages().size()
		and not hud._message_card.is_visible_in_tree()
		and viewport.encloses(hud._clients_button.get_global_rect()) and hud._clients_button.text == "Back to Dispatch",
		"The Clients page lists each client and the messages")
	game._android_back()
	await _steps(2)
	_expect(not hud._clients_panel.is_visible_in_tree() and hud._clients_button.text == "Clients",
		"Back closes the Clients page")
	game._android_back()
	await _return_from_dispatch()
	_press("Career")
	_press("Slot 3   North Yard  ·  Day 1")
	_press("Delete career")
	_press("Delete permanently")
	_press("Slot 3   Empty slot")
	_set_career_name("South Yard")
	_press("Daily work")
	game = _front._game
	hud = game.hud
	hud._start_orientation.pressed.emit()
	await _steps(6)
	await _hold(KEY_A, 8)
	await _hold(KEY_D, 8)
	_expect(game._orientation.step == 1, "The second Orientation moves to step 2")
	hud.pause_pressed.emit()
	_expect(paused and hud._restart.visible and hud._clock_out.visible, "Pause offers Restart and Clock out")
	hud._restart.pressed.emit()
	await _steps(4)
	_expect(not paused and game.phase == Dispatch.Phase.RUNNING and game._orientation.step == 0
		and hud._prompt_text.text == "Steer left and right", "Restart goes back to step 1")
	hud.pause_pressed.emit()
	hud.clock_out_pressed.emit()
	await _steps(5)
	_expect(not paused and game.phase == Dispatch.Phase.READY and game._orientation == null
		and not game.career.orientation_pending() and game.career.cash() == 0 and game.career.day() == 1
		and hud._career_panel.is_visible_in_tree(), "Clocking out ends Orientation with no pay on the Day 1 board")
	game._android_back()
	await _return_from_dispatch()


func _hold(key: Key, frames: int) -> void:
	_send_key(key, true)
	await _steps(frames)
	_send_key(key, false)


func _hold_until(key: Key, reached: Callable, limit: int) -> void:
	_send_key(key, true)
	for frame: int in limit:
		if reached.call():
			break
		await physics_frame
	_send_key(key, false)
	_expect(reached.call(), "Held key %s until the step passed" % OS.get_keycode_string(key))


## Drives forward on W, letting go above the speed cap, until the step passes.
func _approach(game: Dispatch, reached: Callable, cap: float, limit: int) -> void:
	var held := false
	for frame: int in limit:
		if reached.call():
			break
		var want := game.truck.linear_velocity.length() < cap
		if want != held:
			_send_key(KEY_W, want)
			held = want
		await physics_frame
	_send_key(KEY_W, false)
	_expect(reached.call(), "Drove on to step %d, truck at %s, load at %s" % [
		game._orientation.step + 1, game.truck.position, game.shift.loads[0].position])


func _send_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	root.push_input(event)


func _check_career_slots() -> void:
	var buttons := _items(_front._page, "Button")
	_expect(buttons[0].text == "Take your first shift" and buttons.all(func(button: Button) -> bool: return button.text != "Operator"),
		"The first shift leads the Main menu and operator editing is inside it")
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
	_press("Daily work")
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
