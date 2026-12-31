extends SceneTree
const Front := preload("res://scripts/front_end.gd")
const Scene := preload("res://scenes/front_end.tscn")
var menu: Front
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		print("FAIL ", label)
		failures += 1


func _run() -> void:
	root.size = Vector2i(800, 450)
	var path := "res://build/flow-%d.cfg" % Time.get_ticks_usec()
	menu = Scene.instantiate()
	menu.career_path = path
	menu.options_path = path + ".options"
	root.add_child(menu)
	menu._finish_splash()
	menu._show_settings()
	await process_frame
	var helpers := menu._page.find_child("DeliveryHelpers", true, false) as CheckButton
	check(not helpers.button_pressed, "delivery helpers default to first job only")
	menu._back()
	menu._quick_start()
	await frames(12)
	check(menu._game.order.mission == 1, "first job")
	var game := menu._game
	var load = game.shift.loads[0]
	check(game.hud._bay_label == "BAY 02", "destination visible before pickup")
	await _approach(game, func() -> bool: return game.controls.highlight == "lift", 1.0, 470)
	await _hold(KEY_SPACE, 30)
	await _hold(KEY_E, 22)
	check(load.tine_contact, "physical pickup")
	await _approach(game, func() -> bool: return load.position.z < -1.0, 1.2, 560)
	check(game.hud._bay_label.begins_with("BAY 02") and game.hud._bay_label.ends_with(" m"), "distance after lift")
	check(game.hud._objective.text.contains("Bay 02"), "keep destination during carry")
	var camera: Camera3D = game.camera_rig.camera
	var left: float = game.controls._regions.lift.position.x
	game.hud.point_to_bay(camera, camera.to_global(Vector3(4, 0, 2)), "02", 4.0, left)
	check(game.hud._bay_direction == Vector2.RIGHT and game.hud._bay_anchor.x + 90 < left, "turn cue clears lift")
	check(not game.hud._notice_panel.visible, "hints leave the bay marker clear")
	await _approach(game, func() -> bool: return load.position.z < -4.8, 1.2, 560)
	await _hold(KEY_SPACE, 35)
	await _hold(KEY_Q, 45)
	await _hold_until(KEY_S, func() -> bool: return game.phase == game.Phase.FINISHED, 240)
	await frames(99)
	check(menu._screen == Front.Page.RECEIPT, "paid")
	menu._show_home()
	menu._quick_start()
	check(menu._slot_career.cash() == 150, "reopened")
	check(menu._slot_career.take_extra({}) == OK, "extra")
	menu._launch_story()
	await frames(6)
	check(menu._game.hud._bay_label.is_empty() and menu._game.controls.highlight.is_empty(), "extra load is unassisted")
	menu._game._clock_out_shift()
	await frames(32)
	check(menu._slot_career.cash() == 150, "extra preserves cash")
	menu._clear_receipt()
	await frames(3)
	check(menu._screen == Front.Page.DEPOT, "yard")
	menu._work_orders(2)
	await frames(5)
	check(menu._page.size.x <= 800, "work order width")
	menu._showroom(2)
	await frames(5)
	var tester: Button
	for button: Node in menu._page.find_children("*", "Button", true, false):
		if button.text == "Test drive":
			tester = button
	tester.pressed.emit()
	await frames(6)
	check(menu._game.company_owner == null and menu._game.order.demo, "demonstrator")
	menu._game._clock_out_shift()
	await frames(5)
	check(menu._screen == Front.Page.SHOWROOM, "return to Dealer")
	menu._book_page()
	await frames(5)
	menu._yard(true)
	await frames(4)
	menu._close_yard()
	menu._book(2)
	await frames(6)
	menu._game.restart_story()
	await frames(6)
	check(menu._game.order.mission == 2, "restart")
	var stage = menu._game
	check(stage.hud._bay_label.is_empty(), "opening marker stays on first job")
	var stock = stage.shift.loads[0]
	stock.freeze = true
	stock.global_position = stage.order.drops[0]
	stock.linear_velocity = Vector3.ZERO
	stock.angular_velocity = Vector3.ZERO
	await frames(90)
	check(stage.company_owner.company().active.has("checkpoint"), "settled stop saved")
	stage._toggle_pause()
	stage.hud.leave_booked.emit()
	await frames(5)
	check(menu._screen == Front.Page.DEPOT, "return with booking")
	menu._show_settings()
	await frames(2)
	helpers = menu._page.find_child("DeliveryHelpers", true, false) as CheckButton
	helpers.button_pressed = true
	menu._launch_story()
	await frames(25)
	stage = menu._game
	var target: int = stage.shift.objective_load
	check(target > 0 and stage.hud._objective.text.contains("Load %d" % (target + 1)), "target matches the pickup prompt")
	check(stage.hud._bay_label == "BAY " + stage.order.numbers[target], "saved helper points at outstanding load")
	check(stage._bay_edges.global_position.is_equal_approx(stage.order.drops[target]), "yellow edges follow active bay")
	stage._toggle_pause()
	check(stage.hud._bay_label.is_empty(), "no marker over pause")
	stage._toggle_pause()
	check(menu._game.shift.delivered == 1 and menu._game.elapsed > 0.8, "resume delivery count and time")
	stage._toggle_pause()
	stage.hud.leave_booked.emit()
	await frames(5)
	menu._show_settings()
	await frames(2)
	helpers = menu._page.find_child("DeliveryHelpers", true, false) as CheckButton
	check(helpers.button_pressed, "switch remains on")
	helpers.button_pressed = false
	menu._launch_story()
	await frames(8)
	check(menu._game.hud._bay_label.is_empty() and menu._game.controls.highlight.is_empty(), "switch turns helpers off again")
	menu._game._clock_out_shift()
	await frames(25)
	menu.queue_free()
	await process_frame
	# The audio mixer runs in real time even under --fixed-fps.
	for tick: int in 10:
		OS.delay_msec(12)
		await process_frame
	for file: String in [path, path + ".options"]:
		DirAccess.remove_absolute(file)
	print("Story flow failures: ", failures)
	quit(mini(1, failures))


func frames(count: int) -> void:
	for i: int in count:
		await physics_frame


func _hold(key: Key, frames: int) -> void:
	_send_key(key, true)
	await self.frames(frames)
	_send_key(key, false)


func _hold_until(key: Key, reached: Callable, limit: int) -> void:
	_send_key(key, true)
	for frame: int in limit:
		if reached.call():
			break
		await physics_frame
	_send_key(key, false)
	check(reached.call(), "Held key %s until the step passed" % OS.get_keycode_string(key))


## Drives forward on W, letting go above the speed cap, until the step passes.
func _approach(game: Node, reached: Callable, cap: float, limit: int) -> void:
	var held := false
	for frame: int in limit:
		if reached.call():
			break
		var want: bool = game.truck.linear_velocity.length() < cap
		if want != held:
			_send_key(KEY_W, want)
			held = want
		await physics_frame
	_send_key(KEY_W, false)
	check(reached.call(), "Drove on to step %d, truck at %s, load at %s" % [
		1, game.truck.position, game.shift.loads[0].position])


func _send_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	root.push_input(event)
