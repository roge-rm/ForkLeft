extends SceneTree

const FrontEnd := preload("res://scripts/front_end.gd")
const Scene := preload("res://scenes/front_end.tscn")
const HUD := preload("res://scripts/job_hud.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Operator := preload("res://art/kit/operator_art.gd")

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
	_expect(version == "0.2.0" and _has_version(_front._page, version), "Splash shows the build version")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ENTER
	key.pressed = true
	root.push_input(key)
	await process_frame
	_expect(_front._screen == FrontEnd.Page.HOME, "Skip takes the splash to the main menu")
	var radio := _front._radio
	_expect(radio.has_tracks(), "The application radio loads the soundtrack")

	_press("Settings")
	var settings := _items(_front._page, "CheckButton")
	settings[0].button_pressed = false
	settings[1].button_pressed = false
	_choose(_items(_front._page, "OptionButton")[0], 1)
	_expect(not radio.enabled, "Music changes immediately in Settings")
	_press("Back")
	_press("Operator")
	var old_mesh := _front._preview._model
	var inputs := _items(_front._page, "OptionButton")
	for index in inputs.size():
		_choose(inputs[index], 1)
	_expect(inputs.size() == Operator.CHOICES.size() and old_mesh != _front._preview._model,
		"Each appearance option updates the seated preview")
	var options := ConfigFile.new()
	_expect(options.load(_front.options_path) == OK, "Settings and operator changes are saved")
	for field: String in Operator.CHOICES:
		_expect(Operator.read_profile(options)[field] == 1, "Saved operator choice: " + field)
	_press("Back")

	_press("Contracts")
	var game := _front._game
	var operator: Operator = game.truck.get_node("TruckArt/Operator")
	var mesh: ArrayMesh = operator._model.get_node("Workwear/Body").mesh
	var albedos: Array[Color] = []
	for surface in mesh.get_surface_count():
		albedos.append(mesh.surface_get_material(surface).get_shader_parameter("albedo"))
	_expect(Operator.CLOTH[1] in albedos and Operator.VEST[1] in albedos, "The saved operator sits in the player truck")
	_expect(game.job_index == HUD.PAID_SHIFT and game._radio == radio and not game.controls.sound_enabled,
		"Contracts opens with the selected settings and shared radio")
	_expect(game.camera_rig.in_cab and not game.camera_rig.camera.get_cull_mask_value(Operator.HEAD_LAYER),
		"The driver head cannot block the cab view")
	game.camera_rig.set_cab_view(false)
	_expect(game.camera_rig.camera.get_cull_mask_value(Operator.HEAD_LAYER), "Chase view shows the driver head")
	game.hud._action.pressed.emit()
	await _steps(6)
	_expect(game.phase == Dispatch.Phase.RUNNING, "Contract starts from its Dispatch screen")
	game.hud.pause_pressed.emit()
	_expect(paused, "The application shell preserves in-game Pause")
	game.hud.clock_out_pressed.emit()
	await _steps(5)
	game.hud._dispatch_exit.pressed.emit()
	await _steps(5)
	await _return_from_dispatch()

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
	_expect(_front._radio == radio and not radio.enabled, "Music settings remain applied across modes")
	DirAccess.remove_absolute(_front.options_path)
	DirAccess.remove_absolute(_front.career_path)
	_front.queue_free()
	await process_frame
	if _failures == 0:
		print("Front end passed: launch, all modes, settings, shared radio and saved seated operator.")
	quit(mini(_failures, 1))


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
