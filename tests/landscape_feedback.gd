extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const Truck := preload("res://scripts/truck.gd")
const Sound := preload("res://scripts/work_audio_clips.gd").Sound

var _scene
var _controls
var _rig
var _feedback
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_scene = MAIN.instantiate()
	_scene.best_path = "user://landscape-feedback-%d.cfg" % Time.get_ticks_usec()
	_scene.options_path = _scene.best_path + ".options"
	root.add_child(_scene)
	_scene.select_job(0)
	_controls = _scene.get_node("DriveInput")
	_rig = _scene.get_node("CameraRig")
	_feedback = _controls.get_node("TruckFeedback")

	var args := OS.get_cmdline_user_args()
	if "--reach" in args:
		await _check_reach()
		await _close_scene()
		if _failures == 0:
			print("Reach input and high-lift camera checks passed.")
		quit(mini(_failures, 1))
		return
	if "--brakes" in args or "--layout" in args:
		await _steps(3)
		await _check_brakes(Vector2i(800, 450))
		await _check_brakes(Vector2i(1000, 450))
		if "--layout" in args:
			await _check_landscape(Vector2i(800, 450))
			await _check_landscape(Vector2i(1000, 450))
			await _check_drive_lock()
			await _check_attachments()
		await _close_scene()
		if _failures == 0:
			print("Landscape touch checks passed at 16:9 and 20:9.")
		quit(mini(_failures, 1))
		return

	await _check_landscape(Vector2i(800, 450))
	await _check_landscape(Vector2i(1000, 450))
	await _check_snap_back()
	await _check_drive_reversal()
	await _check_drive_lock()
	await _check_feedback()
	await _check_attachments()
	await _close_scene()
	if _failures == 0:
		print("Landscape feedback passed: separate steering and drive, attachment controls, fork cues and sounds.")
	quit(mini(_failures, 1))


func _close_scene() -> void:
	DirAccess.remove_absolute(_scene.options_path)
	_scene.queue_free()
	await _steps(2)
	# Give the mixer time to release playback when running at fixed fps.
	for tick: int in 10:
		OS.delay_msec(12)
		await process_frame


func _check_brakes(window_size: Vector2i) -> void:
	root.size = window_size
	_scene.start_or_restart()
	await _steps(30)
	var boxes: Dictionary = _controls._regions
	var brake_box: Rect2 = boxes.brake
	var pedal: Rect2 = boxes.drive
	var canvas := Rect2(Vector2.ZERO, _controls.size)
	_expect(canvas.encloses(brake_box) and brake_box.end.x < canvas.get_center().x and not boxes.has("park"),
		"Service and parking brake share one control at %s" % window_size)
	for name: String in boxes:
		if name != "brake":
			_expect(not brake_box.intersects(boxes[name]), "The Brake bar leaves %s clear" % name)
	var forward := pedal.position + pedal.size * Vector2(0.5, 0.24)
	var outside := Vector2(pedal.position.x - 14.0, forward.y)
	_touch(0, forward, true)
	_slide(0, outside)
	_touch(0, outside, false)
	await _steps(30)
	_expect(_controls._locked_drive > 0.0 and _scene.truck.linear_velocity.z < -0.5,
		"Truck is moving under drive lock")
	var lift_box: Rect2 = boxes.lift
	var lift_at := lift_box.position + lift_box.size * Vector2(0.5, 0.12)
	var steer_box: Rect2 = boxes.steer
	var steer_at := steer_box.position + steer_box.size * Vector2(0.77, 0.5)
	_touch(0, brake_box.get_center(), true)
	_touch(1, lift_at, true)
	_touch(2, steer_at, true)
	_expect(_controls.brake_amount == 1.0 and _controls.drive == 0.0 and _controls._locked_drive == 0.0
		and _controls.lift == 1.0 and _controls.steer > 0.0, "Brake cancels drive lock while lift and steer still work")
	await _steps(45)
	_expect(_scene.truck.linear_velocity.length() < 0.10, "Holding Brake stops the truck")
	_touch(2, steer_at, false)
	_touch(1, lift_at, false)
	_touch(0, brake_box.get_center(), false, true)
	_expect(_controls.brake_amount == 0.0 and _controls.drive == 0.0, "Cancelling the brake touch releases it")

	var brake_at := brake_box.get_center()
	var down := Vector2(brake_at.x, brake_box.end.y + 18.0)
	_touch(0, brake_at, true)
	_slide(0, down)
	_touch(0, down, false)
	_expect(not _controls.parking_brake and _controls.brake_amount == 0.0,
		"Dragging down into the camera row leaves Park off")
	var barely_out := Vector2(brake_box.end.x + 2.0, brake_at.y)
	_touch(0, brake_at, true)
	_slide(0, barely_out)
	_touch(0, barely_out, false)
	_expect(not _controls.parking_brake, "A wobble just over the edge leaves Park off")
	var clear_edge := Vector2(brake_box.end.x + 20.0, brake_at.y)
	_touch(0, brake_at, true)
	_slide(0, barely_out)
	_slide(0, clear_edge)
	_expect(_controls.parking_brake and _controls.brake_amount == 1.0, "A full rightward swipe parks the truck")
	_touch(0, clear_edge, false)
	_scene.hud.pause_pressed.emit()
	_scene.hud.pause_pressed.emit()
	_expect(_controls.parking_brake and _controls.brake_amount == 1.0, "Park stays applied after Pause")
	_touch(1, forward, true)
	_expect(_controls.drive == 0.0, "Park blocks throttle")
	_touch(0, brake_at, true)
	_touch(0, brake_at, false)
	_expect(not _controls.parking_brake and _controls.drive == 0.0, "Releasing Park waits for neutral")
	_touch(1, forward, false)
	_touch(1, forward, true)
	_expect(_controls.drive > 0.0, "Fresh throttle works after releasing Park")
	_touch(1, forward, false)
	_press_key(KEY_P)
	_expect(_controls.parking_brake, "P applies the parking brake")
	_scene.start_or_restart()
	await _steps(8)
	_expect(not _controls.parking_brake and _controls.brake_amount == 0.0, "A restart clears Park")


func _press_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	_controls._input(event)
	event.pressed = false
	_controls._input(event)


func _check_landscape(window_size: Vector2i) -> void:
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
		for other: String in _controls._regions:
			if name != other and _controls._region_enabled(name) and _controls._region_enabled(other):
				_expect(not region.intersects(_controls._regions[other]), "%s and %s are separate" % [name, other])

	_expect(not _rig.in_cab and _rig.camera.global_position.z > _scene.truck.position.z,
		"Chase view sits behind the truck at %s" % window_size)
	var steering: Rect2 = _controls._regions.steer
	var drive: Rect2 = _controls._regions.drive
	var look_back: Rect2 = _controls._regions.back
	var look_front: Rect2 = _controls._regions.front
	var camera_button: Rect2 = _controls._regions.camera
	var snap_button: Rect2 = _controls._regions.snap
	var view_row := look_back.merge(snap_button)
	var brake_box: Rect2 = _controls._regions.brake
	_expect(view_row.position.y > brake_box.end.y and brake_box.position.y > steering.end.y
		and is_equal_approx(view_row.position.x, steering.position.x)
		and is_equal_approx(view_row.end.x, steering.end.x) and is_equal_approx(view_row.end.y, drive.end.y),
		"Steering, Brake and camera controls share a column and line up with the bottom of Drive")
	var lift_rocker: Rect2 = _controls._regions.lift
	var tilt_rocker: Rect2 = _controls._regions.tilt
	_expect(steering.end.x < canvas.get_center().x and drive.position.x > canvas.get_center().x,
		"The sliders are on opposite sides of the screen")
	_expect(_controls._regions.attachment.end.y < lift_rocker.position.y and lift_rocker.end.y < drive.position.y,
		"The attachment pad and mast switches stack above drive")
	_expect(_rig.camera.keep_aspect == Camera3D.KEEP_HEIGHT, "The landscape camera widens the horizontal view")
	var steer_right := steering.position + steering.size * Vector2(0.86, 0.88)
	var forward := drive.position + drive.size * Vector2(0.86, 0.16)
	var reverse := drive.position + drive.size * Vector2(0.86, 0.84)
	var creep := drive.position + drive.size * Vector2(0.8, 0.60)
	var brake_at := drive.position + drive.size * Vector2(0.16, 0.34)
	var lift_up := lift_rocker.position + lift_rocker.size * Vector2(0.5, 0.12)
	var tilt_up := tilt_rocker.position + tilt_rocker.size * Vector2(0.5, 0.12)
	var tilt_down := tilt_rocker.position + tilt_rocker.size * Vector2(0.5, 0.88)
	_controls.driving_enabled = true
	_touch(2, look_back.get_center(), true)
	_touch(2, look_back.get_center(), false)
	_rig.yaw = 0.55
	_touch(2, look_front.get_center(), true)
	_touch(2, look_front.get_center(), false)
	_expect(not _controls.looking_back and is_zero_approx(_rig.yaw), "Front view clears rear view and recentres the camera")
	_touch(2, camera_button.get_center(), true)
	_touch(2, camera_button.get_center(), false)
	_expect(_rig.in_cab, "Camera icon switches from chase to cab")
	_touch(2, camera_button.get_center(), true)
	_touch(2, camera_button.get_center(), false)
	_expect(not _rig.in_cab, "Camera icon switches back to chase")
	_touch(2, look_back.get_center(), true)
	_touch(2, look_back.get_center(), false)
	_touch(2, look_back.get_center(), true)
	_touch(2, look_back.get_center(), false)
	_expect(_controls.looking_back, "Repeated rear selection keeps the rear view")
	_touch(0, steering.get_center(), true)
	_slide(0, steering.position + steering.size * Vector2(0.5, 0.1))
	_expect(_controls.steer == 0.0 and _controls.drive == 0.0, "Vertical steering motion has no effect")
	_slide(0, steering.position + steering.size * Vector2(0.62, 0.22))
	_expect(_controls.steer > 0.2 and _controls.steer < 0.4, "Small horizontal travel gives partial steering")
	_slide(0, steer_right)
	_expect(_controls.steer == 1.0 and _controls.drive == 0.0, "Steering never drives the truck")
	_touch(1, reverse, true)
	_expect(_controls.steer == 1.0 and _controls.drive == -1.0 and _controls.looking_back,
		"Two thumbs can steer and reverse in the rear view")
	_slide(1, drive.position + drive.size * Vector2(0.08, 0.84))
	_expect(_controls.steer == 1.0 and _controls.drive == -1.0,
		"Horizontal drive motion changes neither throttle nor steering")
	_slide(1, creep)
	_expect(_controls.drive < -0.2 and _controls.drive > -0.4 and not _controls.brake,
		"Small vertical travel gives reverse crawl")
	_scene.truck.linear_velocity = Vector3.BACK
	_slide(1, brake_at)
	_expect(_controls.steer == 1.0 and _controls.drive == 0.0 and _controls.brake_amount > 0.4
		and _controls.brake_amount < 0.6 and _controls.looking_back,
		"Steering stays active during partial braking in reverse")
	_slide(1, forward)
	_expect(_controls.brake_amount == 1.0 and _controls.looking_back, "Full slider travel brakes fully")
	_slide(1, drive.get_center())
	_expect(_controls.steer == 1.0 and _controls.drive == 0.0 and _controls.brake_amount == 0.0,
		"Returning drive to centre releases the brake while steering stays active")
	_scene.truck.linear_velocity = Vector3.ZERO
	_slide(1, forward)
	_expect(_controls.drive > 0.90 and not _controls.looking_back and _controls.steer == 1.0,
		"Driving forward restores forward view")
	_slide(1, lift_up)
	_expect(_controls.lift == 0.0 and _controls.drive > 0.90,
		"A drive gesture stays on the slider if it passes over Lift")
	_touch(1, lift_up, false)
	_touch(1, lift_up, true)
	_expect(_controls.lift == 1.0 and _controls.steer == 1.0 and _controls.drive == 0.0,
		"Lift works with steering held after releasing drive")
	_slide(1, lift_rocker.position + lift_rocker.size * Vector2(0.5, 0.43))
	var fine_lift: float = _controls.lift
	_expect(fine_lift > 0.0 and fine_lift < 0.15, "Lift runs slowly near centre")
	_slide(1, lift_rocker.position + lift_rocker.size * Vector2(0.5, 0.28))
	_expect(_controls.lift > fine_lift and _controls.lift < 1.0, "Lift speeds up with thumb travel")
	_slide(1, lift_rocker.get_center())
	_expect(_controls.lift == 0.0, "Lift stops at centre")
	_slide(1, lift_rocker.position + lift_rocker.size * Vector2(0.5, 0.57))
	_expect(is_equal_approx(_controls.lift, -fine_lift), "Lowering has the same fine control")
	_slide(1, tilt_up)
	_expect(_controls.tilt == -1.0 and _controls.lift == 0.0 and _controls.steer == 1.0,
		"Sliding from Lift to Tilt leaves steering intact")
	_slide(1, tilt_rocker.position + tilt_rocker.size * Vector2(0.5, 0.43))
	_expect(is_equal_approx(_controls.tilt, -fine_lift), "Tilt up gives a small forward adjustment near centre")
	_slide(1, tilt_rocker.position + tilt_rocker.size * Vector2(0.5, 0.57))
	_expect(is_equal_approx(_controls.tilt, fine_lift), "Tilt down gives a small back adjustment near centre")
	_slide(1, tilt_up)
	_touch(3, lift_up, true)
	_slide(3, tilt_down)
	_expect(_controls.tilt == -1.0 and _controls.steer == 1.0,
		"A waiting touch cannot override the occupied tilt switch")
	_touch(1, tilt_up, false, true)
	_expect(_controls.tilt == 1.0, "The waiting finger takes over after the original rocker finger lifts")
	_touch(3, tilt_down, false)
	_touch(0, steer_right, false)
	_expect(_controls._drive_puck == 0.0 and _controls._steer_puck == 0.0 and _controls.steer == 0.0,
		"Letting go centres both sliders")
	_touch(2, look_back.get_center(), true)
	_touch(2, look_back.get_center(), false)
	_controls.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_expect(_controls.steer == 0 and _controls.drive == 0 and not _controls.looking_back,
		"Focus loss releases all touches")
	_controls.driving_enabled = false

	_rig.set_cab_view(true)
	await _steps(3)
	await process_frame
	await process_frame
	_expect(_rig.in_cab and _controls.fork_cues.size() == 2, "Cab shows two fork cues at %s" % window_size)
	for cue: Vector2 in _controls.fork_cues:
		_expect(_controls._fork_cue_visible(cue),
			"Cab cue %s is visible above controls at %s" % [cue, window_size])
	_rig.set_cab_view(false)
	await _steps(3)


func _check_snap_back() -> void:
	_scene.start_or_restart()
	await _steps(3)
	var snap: Vector2 = _controls._regions.snap.get_center()
	var point := Vector2(350, 200)
	var motion := Vector2(25, -12)
	var start := Vector2(-0.34, 0.12)
	_rig.yaw = start.x
	_rig.pitch = start.y
	_touch(0, snap, true)
	_touch(0, snap, false)
	_touch(0, point, true)
	_slide(0, point + motion, motion)
	var dragged := Vector2(float(_rig.yaw), float(_rig.pitch))
	_rig._process(2.1)
	_expect(dragged != start and dragged.is_equal_approx(Vector2(_rig.yaw, _rig.pitch)),
		"Snap back waits while the drag is held")
	_touch(0, point + motion, false)
	_rig._process(1.95)
	_expect(dragged.is_equal_approx(Vector2(_rig.yaw, _rig.pitch)), "View stays moved for two seconds after release")
	_rig._process(0.20)
	_expect(_rig.yaw > dragged.x and _rig.yaw < start.x, "The return eases towards the saved heading")
	_rig._process(0.25)
	_expect(start.is_equal_approx(Vector2(_rig.yaw, _rig.pitch)), "Snap back restores the pre-drag yaw and pitch")

	_touch(0, point, true)
	_slide(0, point + motion, motion)
	_touch(0, point + motion, false)
	_touch(0, snap, true)
	_touch(0, snap, false)
	_rig._process(2.1)
	_expect(dragged.is_equal_approx(Vector2(_rig.yaw, _rig.pitch)), "Turning Snap back off cancels a pending return")
	var front: Vector2 = _controls._regions.front.get_center()
	_touch(0, front, true)
	_touch(0, front, false)


func _check_drive_reversal() -> void:
	_scene.start_or_restart()
	await _steps(30)
	var pedal: Rect2 = _controls._regions.drive
	var forward := pedal.position + pedal.size * Vector2(0.5, 0.16)
	var reverse := pedal.position + pedal.size * Vector2(0.5, 0.84)
	_touch(0, forward, true)
	await _steps(32)
	_expect(_scene.truck.linear_velocity.z < -0.8, "Pushing up from rest drives forward")
	_slide(0, reverse)
	_expect(_controls.drive == 0.0 and _controls.brake_amount == 1.0,
		"Pulling down while moving forward applies the brake")
	await _check_brake_then_drive(-1.0)
	_expect(_scene.truck.linear_velocity.z > 0.25, "Holding down after the stop drives backwards")
	_slide(0, forward)
	_expect(_controls.drive == 0.0 and _controls.brake_amount == 1.0,
		"Pushing up while moving backwards applies the brake")
	await _check_brake_then_drive(1.0)
	_expect(_scene.truck.linear_velocity.z < -0.25, "Holding up after the stop drives forwards")
	_touch(0, forward, false)
	_expect(_controls.drive == 0.0 and _controls.brake_amount == 0.0, "Releasing the stick coasts")


func _check_brake_then_drive(direction: float) -> void:
	for frame: int in 90:
		await physics_frame
		if _controls.drive == direction:
			_expect(_scene.truck.linear_velocity.z * direction <= _controls.STOP_SPEED + 0.01,
				"Drive only changes direction near a stop")
			await _steps(16)
			return
	_expect(false, "Held stick resumes driving after braking to a stop")


func _check_drive_lock() -> void:
	_scene.start_or_restart()
	await _steps(30)
	var pedal: Rect2 = _controls._regions.drive
	var forward := pedal.position + pedal.size * Vector2(0.5, 0.35)
	var reverse := pedal.position + pedal.size * Vector2(0.5, 0.65)
	var lift: Rect2 = _controls._regions.lift
	var lift_up := lift.position + lift.size * Vector2(0.5, 0.12)
	var barely_out := Vector2(pedal.position.x - 1.0, forward.y)
	var fully_out := Vector2(pedal.position.x - 16.0, forward.y)

	_touch(0, forward, true)
	_slide(0, barely_out)
	_touch(0, barely_out, false)
	_expect(_controls.drive == 0.0, "A wobble across the edge followed by release coasts")
	_touch(0, forward, true)
	_slide(0, lift_up)
	_touch(0, lift_up, false)
	_expect(_controls.drive == 0.0 and _controls.lift == 0.0,
		"A drag out of the top neither locks nor operates the lift")
	_touch(0, lift_up, true)
	_slide(0, forward)
	_slide(0, fully_out)
	_touch(0, fully_out, false)
	_expect(_controls.drive == 0.0, "A gesture that starts on Lift never locks drive")

	_touch(0, forward, true)
	var request: float = _controls.drive
	_slide(0, barely_out)
	_slide(0, fully_out)
	_touch(0, fully_out, false)
	_expect(is_equal_approx(_controls.drive, request) and request > 0.0, "Sliding clear of the side locks partial drive")
	_touch(0, lift_up, true)
	await _steps(24)
	_expect(is_equal_approx(_controls.drive, request) and _controls.lift == 1.0,
		"The freed thumb operates Lift while locked drive continues")
	_touch(0, lift_up, false)
	_touch(0, reverse, true)
	_expect(_controls.brake_amount > 0.0, "Touching drive again cancels the lock and allows braking")
	var brake_exit := Vector2(fully_out.x, reverse.y)
	_slide(0, brake_exit)
	_touch(0, brake_exit, false)
	_expect(_controls.drive == 0.0 and _controls.brake_amount == 0.0,
		"A lateral exit while braking never locks a reverse command")

	_touch(0, forward, true)
	_slide(0, fully_out)
	_touch(0, fully_out, false)
	_touch(0, pedal.get_center(), true)
	_touch(0, pedal.get_center(), false)
	_expect(_controls.drive == 0.0, "Tapping the centre cancels the lock and coasts")
	_touch(0, forward, true)
	_slide(0, fully_out)
	_touch(0, fully_out, false)
	_scene.hud.pause_pressed.emit()
	_scene.hud.pause_pressed.emit()
	_expect(_controls.drive == 0.0, "The lock clears across pause and resume")


func _check_feedback() -> void:
	_scene.start_or_restart()
	await _steps(30)
	_expect(not _controls.stability_warning, "A parked truck is stable")
	_expect(_controls._readout_remaining == 0.0, "Idle forks leave the race readout hidden")
	var tilt_rocker: Rect2 = _controls._regions.tilt
	var tilt_up := tilt_rocker.position + tilt_rocker.size * Vector2(0.5, 0.12)
	var tilt_down := tilt_rocker.position + tilt_rocker.size * Vector2(0.5, 0.88)
	_controls.lift = 1.0
	await _steps(16)
	_controls.lift = 0.0
	var level_tip := _tip_height()
	_touch(0, tilt_up, true)
	await _steps(5)
	_expect(_tip_height() < level_tip - 0.02 and _controls.lift == 0.0 and _controls._readout_remaining > 0.0,
		"Pushing Tilt up tips the forks down and shows the fork readout")
	_slide(0, tilt_down)
	await _steps(12)
	_expect(_tip_height() > level_tip + 0.02, "Pulling Tilt down tips the forks back")
	_touch(0, tilt_down, false)
	_expect(_controls.tilt == 0.0 and _controls._readout_remaining > 0.0,
		"Releasing tilt stops tilt input and leaves a brief readout")
	_controls._process(_controls.FORK_READOUT_TIME + 0.1)
	_expect(_controls._readout_remaining == 0.0, "The readout fades after the adjustment")

	_controls.lift = 1.0
	await _steps(16)
	_expect(_feedback._loops[Sound.PUMP].playing, "Carriage movement starts the pump loop")
	_controls.lift = 0.0
	await _steps(14)
	_expect(not _feedback._loops[Sound.PUMP].playing, "The pump stops when the lift stops")

	_controls.drive = 0.75
	await _steps(38)
	_expect(_feedback._loops[Sound.ROLL].playing, "Moving grounded tires play the rolling loop")
	_controls.sound_enabled = false
	await _steps(12)
	_expect(not _feedback._loops[Sound.ROLL].playing, "Muting stops the rolling loop")
	_controls.sound_enabled = true
	_controls.brake = true
	_controls.drive = 0.0

	var position: Vector3 = _scene.pallet.position + Vector3.UP * 0.70
	_scene._reset_body(_scene.pallet, position, false)
	await _steps(31)
	_expect(_feedback._variant.has(Sound.WOOD), "A falling load triggers the contact sound")

	_scene.truck.rotation.z = 0.34
	for i: int in 10:
		_feedback._update_warning(1.0 / 60.0, true)
	_expect(_controls.stability_warning, "A leaning truck shows the warning")
	_controls.driving_enabled = false
	_controls.sound_enabled = false
	await _steps(2)
	_expect(not _controls.stability_warning, "The warning clears outside an active job")


func _tip_height() -> float:
	return _scene.truck.to_local(_scene.mast.tine_tips()[0]).y


func _check_attachments() -> void:
	_expect(not _controls._region_enabled("attachment"), "Counterbalance has no attachment pad")
	_scene.hud._truck.pressed.emit()
	await _steps(3)
	_expect(_scene.truck.profile_index == 1 and _controls._region_enabled("attachment"),
		"Selecting Compact enables its attachment pad")
	_scene.start_or_restart()
	await _steps(30)
	var stick: Rect2 = _controls._regions.drive
	var pad: Rect2 = _controls._regions.attachment
	var drive_hold := stick.position + stick.size * Vector2(0.65, 0.38)
	var shift := pad.position + pad.size * Vector2(0.8, 0.43)
	var spread := pad.position + pad.size * Vector2(0.55, 0.2)
	var mast = _scene.mast
	_touch(0, drive_hold, true)
	_touch(1, shift, true)
	_expect(_controls.steer == 0.0 and _controls.drive > 0.0 and _controls.fork_shift == 1.0
		and _controls.fork_spread == 0.0, "Driving and side shift work together")
	_slide(1, spread)
	_expect(_controls.fork_spread == 0.0, "A side-shift gesture stays on its starting axis")
	_slide(1, shift)
	await _steps(16)
	_expect(mast.side_shift > 0.03 and is_equal_approx(mast.half_spacing, mast.TINE_SPACING),
		"Side shift moves both forks without changing their spacing")
	_touch(1, shift, false)
	_touch(1, spread, true)
	await _steps(16)
	_expect(_controls.fork_shift == 0.0 and mast.half_spacing > mast.TINE_SPACING + 0.025,
		"A new gesture can widen the forks")
	var tips: PackedVector3Array = mast.tine_tips()
	_expect(absf(tips[0].distance_to(tips[1]) - 2.0 * mast.half_spacing) < 0.005,
		"Both physical tines follow the spacing adjustment")
	_scene.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_expect(paused and _controls.fork_shift == 0.0 and _controls.fork_spread == 0.0 and _controls.drive == 0.0,
		"Pausing releases both sticks")
	_scene.start_or_restart()
	await _steps(3)
	_expect(not paused and is_zero_approx(mast.side_shift) and is_equal_approx(mast.half_spacing, mast.TINE_SPACING),
		"Restart centres side shift and restores the default spacing")


func _check_reach() -> void:
	root.size = Vector2i(1000, 450)
	await _steps(3)
	_scene.start_or_restart()
	await _steps(8)
	_scene.truck.apply_profile(Truck.REACH)
	var mast = _scene.mast
	var pad: Rect2 = _controls._regions.attachment
	var extend := pad.position + pad.size * Vector2(0.50, 0.17)
	var retract := pad.position + pad.size * Vector2(0.50, 0.83)
	var shift := pad.position + pad.size * Vector2(0.81, 0.50)
	var steer: Rect2 = _controls._regions.steer
	var turn := steer.position + steer.size * Vector2(0.82, 0.50)
	_touch(0, turn, true)
	_touch(1, extend, true)
	_expect(_controls._region_enabled("attachment") and _controls.reach == 1.0
		and _controls.steer > 0.5 and _controls.fork_spread == 0.0, "Reach and steering can be held together")
	_slide(1, shift)
	_expect(_controls.fork_shift == 0.0 and _controls.reach == 0.0, "The vertical gesture keeps its axis")
	_slide(1, extend)
	await _steps(36)
	var extended: float = mast.reach_extension
	_expect(extended > 0.08 and absf(mast.side_shift) < 0.001, "The carriage extends without shifting")
	_touch(1, extend, false)
	_touch(0, turn, false)
	_touch(1, retract, true)
	_expect(_controls.reach == -1.0, "The lower half retracts the carriage")
	await _steps(30)
	_touch(1, retract, false)
	_expect(mast.reach_extension < extended - 0.06 and _controls.reach == 0.0, "Release centres Reach input")
	_touch(1, shift, true)
	_expect(_controls.fork_shift == 1.0 and _controls.reach == 0.0, "A fresh horizontal gesture controls side shift")
	_touch(1, shift, false)

	mast.height = mast.max_height - 0.25
	mast._update_shapes()
	_rig.set_cab_view(true)
	await process_frame
	await process_frame
	_expect(_controls.fork_cues.size() == 2 and -_rig.camera.global_basis.z.y > 0.5,
		"Cab view tracks both high fork tips")
	for cue: Vector2 in _controls.fork_cues:
		_expect(_controls._fork_cue_visible(cue), "The high fork cue clears the touch controls")
	_rig.set_cab_view(false)
	await process_frame
	await process_frame
	for tip: Vector3 in mast.tine_tips():
		_expect(_rig.camera.is_position_in_frustum(tip), "Chase view keeps the raised forks in frame")
	_controls.looking_back = true
	_rig.set_cab_view(true)
	await process_frame
	await process_frame
	_expect(_controls.fork_cues.is_empty() and absf(_rig.camera.global_basis.z.y) < 0.28,
		"Rear cab view stays near the horizon with the mast raised")
	_controls.looking_back = false


func _touch(index: int, point: Vector2, pressed: bool, cancelled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	event.canceled = cancelled
	root.push_input(event, true)


func _slide(index: int, point: Vector2, relative := Vector2.ZERO) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	event.relative = relative
	root.push_input(event, true)


func _steps(count: int) -> void:
	for i: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
