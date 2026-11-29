extends SceneTree

const MAIN := preload("res://scenes/main.tscn")

var _scene
var _controls
var _rig
var _feedback
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_scene = MAIN.instantiate()
	_scene.best_path = "user://portrait-feedback-%d.cfg" % Time.get_ticks_usec()
	_scene.options_path = _scene.best_path + ".options"
	root.add_child(_scene)
	_controls = _scene.get_node("DriveInput")
	_rig = _scene.get_node("CameraRig")
	_feedback = _controls.get_node("TruckFeedback")

	await _check_portrait(Vector2i(450, 800))
	await _check_portrait(Vector2i(360, 880))
	await _check_feedback()
	DirAccess.remove_absolute(_scene.options_path)
	_scene.queue_free()
	await _steps(2)
	if _failures == 0:
		print("Portrait feedback passed: short/tall controls, both views, fork cues, sounds and low stability.")
	quit(mini(_failures, 1))


func _check_portrait(window_size: Vector2i) -> void:
	root.size = window_size
	await _steps(4)
	await process_frame
	await process_frame
	var canvas := Rect2(Vector2.ZERO, _controls.size)
	_expect(absf(_controls.size.aspect() - Vector2(window_size).aspect()) < 0.002,
		"Controls follow the window aspect at %s" % window_size)
	for name: String in _controls._regions:
		var region: Rect2 = _controls._regions[name]
		_expect(canvas.encloses(region), "%s is on screen at %s" % [name, window_size])
		_expect(region.position.y > _scene.hud.size.y, "%s is below dispatch" % name)
		for other: String in _controls._regions:
			if name != other:
				_expect(not region.intersects(_controls._regions[other]), "%s and %s are separate" % [name, other])

	_expect(not _rig.in_cab and _rig.camera.global_position.z > _scene.truck.position.z,
		"Chase view sits behind the truck at %s" % window_size)
	var steer: Rect2 = _controls._regions.steer
	var pedal: Rect2 = _controls._regions.drive
	var look_back: Rect2 = _controls._regions.back
	_controls.driving_enabled = true
	_touch(0, steer.position + steer.size * Vector2(0.8, 0.5), true)
	_touch(1, pedal.position + pedal.size * Vector2(0.5, 0.9), true)
	_touch(2, look_back.get_center(), true)
	_expect(_controls.steer > 0 and _controls.drive < 0 and _controls.looking_back,
		"Steer, reverse and look-back can be held together")
	_controls.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_expect(_controls.steer == 0 and _controls.drive == 0 and not _controls.looking_back,
		"Focus loss releases all touches")
	_controls.driving_enabled = false

	_tap_view()
	await _steps(3)
	await process_frame
	await process_frame
	_expect(_rig.in_cab and _controls.fork_cues.size() == 2, "Cab shows two fork cues at %s" % window_size)
	for cue: Vector2 in _controls.fork_cues:
		_expect(canvas.has_point(cue) and cue.y < _controls._regions.lift.position.y - 32.0,
			"Cab cue %s is visible above controls at %s" % [cue, window_size])
	_tap_view()
	await _steps(3)


func _check_feedback() -> void:
	_scene.start_or_restart()
	await _steps(30)
	_expect(not _controls.stability_warning, "A parked truck is stable")
	_controls.lift = 1.0
	await _steps(16)
	_expect(_feedback._motor.playing, "Carriage movement starts the motor loop")
	_controls.lift = 0.0
	await _steps(14)
	_expect(not _feedback._motor.playing, "The motor stops when the lift stops")

	_controls.drive = 0.75
	await _steps(38)
	_expect(_feedback._tires.playing, "Moving grounded tires play the rolling loop")
	_controls.sound_enabled = false
	await _steps(12)
	_expect(not _feedback._tires.playing, "Muting stops the rolling loop")
	_controls.sound_enabled = true
	_controls.brake = true
	_controls.drive = 0.0

	var position: Vector3 = _scene.pallet.position + Vector3.UP * 0.70
	_scene._reset_body(_scene.pallet, position, false)
	await _steps(31)
	_expect(_feedback._impact_delay > 0.0, "A falling load triggers the contact sound")

	_scene.truck.rotation.z = 0.34
	for i: int in 10:
		_feedback._update_warning(1.0 / 60.0, true)
	_expect(_controls.stability_warning, "A leaning truck shows the warning")
	_controls.driving_enabled = false
	_controls.sound_enabled = false
	await _steps(2)
	_expect(not _controls.stability_warning, "The warning clears outside an active job")


func _tap_view() -> void:
	var view: Rect2 = _controls._regions.view
	_touch(3, view.get_center(), true)
	_touch(3, view.get_center(), false)


func _touch(index: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	_controls._input(event)


func _steps(count: int) -> void:
	for i: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
