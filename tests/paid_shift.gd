extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Dispatch := preload("res://scripts/dispatch.gd")
const Shift := preload("res://scripts/paid_shift.gd")
const Delivery := preload("res://scripts/delivery.gd")
const HUD := preload("res://scripts/job_hud.gd")
const Truck := preload("res://scripts/truck.gd")
const Shell := preload("res://art/kit/receiving_shell.gd")

var _game: Dispatch
var _failures := 0
var _warnings := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(800, 450)
	_game = Main.instantiate()
	_game.options_path = "user://paid-shift-%d.cfg" % Time.get_ticks_usec()
	root.add_child(_game)
	await _steps(3)
	_expect(_game.job_index == HUD.PAID_SHIFT and "Morning Receiving" in _game.hud._objective.text,
		"Dispatch opens on Morning Receiving")
	_game.hud.action_pressed.emit()
	await _steps(20)
	_expect(_game.phase == Dispatch.Phase.RUNNING and _game.shift.loads.size() == 5,
		"Start shift opens five physical loads")

	if "--balance" in OS.get_cmdline_user_args():
		await _check_mini_balance()
		DirAccess.remove_absolute(_game.options_path)
		if _failures == 0:
			print("Mini balance passed: a recoverable lean, a stranded tip and a full roll.")
		quit(mini(_failures, 1))
		return

	var elapsed := _game.elapsed
	_game.hud.pause_pressed.emit()
	await _steps(10)
	_expect(is_equal_approx(_game.elapsed, elapsed), "Pause holds the shift clock")
	_game.hud.pause_pressed.emit()
	_expect(_game.shift.loads[0].mass > 0, "Contract freight has mass")
	await _check_ramp_restart()
	await _check_ramp()
	await _pick_up_first_load()
	await _check_loaded_ramp_restart()

	# A pallet numbered for another bay cannot earn pay.
	_place(0, Shift.DROPS[1])
	await _steps(35)
	_expect(_game.shift.delivered == 0, "Wrong bay is rejected")

	# A stationary spill remains recoverable, even when the pallet rests on its side.
	var spilled := _game.shift.loads[0]
	spilled.global_transform = Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(-0.9, 0.6, 1.1))
	spilled.sleeping = false
	await _steps(40)
	_expect(not spilled.cargo_damaged and _game.shift.delivered == 0,
		"An intact low spill can be recovered")
	_game.elapsed = 476.5
	await _deliver(0, 5)
	_expect_net(400, 16, 0, 416, "Clean finish earns two minutes of bonus")
	_expect("Net pay  C$416" in _game.hud._clock.text, "Invoice panel shows the settled net pay")

	await _next_shift()
	_game.elapsed = 594.0
	await _deliver(0, 5)
	_expect_net(400, 0, 0, 400, "Slow clean finish earns the full rate")

	await _next_shift()
	await _deliver(0, 4)
	_game.elapsed = Shift.DEADLINE
	await _steps(3)
	_expect_net(320, 0, 0, 320, "Deadline pays for four accepted loads")

	await _next_shift()
	var destroyed := _game.shift.loads[4]
	destroyed.position = Vector3(6.65, 2.2, -4.70)
	destroyed.reset_physics_interpolation()
	destroyed.sleeping = false
	await _steps(65)
	_expect(destroyed.cargo_damaged, "A hard fall damages contract stock")
	await _deliver(0, 4)
	_expect_net(320, 0, 90, 230, "A write-off costs $90 exactly once")

	await _next_shift()
	await _deliver(0, 1)
	_place(0, Shift.DROPS[1])
	await _steps(30)
	_expect(_game.shift.delivered == 0, "Moving an accepted load to a wrong bay clears its acceptance")
	_place(0, Shift.DROPS[0])
	await _steps(30)
	_game.hud.pause_pressed.emit()
	_game.hud.clock_out_pressed.emit()
	await _steps(3)
	_expect_net(80, 0, 0, 80, "Clocking out settles a previously accepted load only once")

	await _next_shift()
	await _check_tip()
	await _next_shift()
	await _check_mini_balance()
	await _next_shift()
	await _check_notices()
	await _check_grades()

	DirAccess.remove_absolute(_game.options_path)
	if _failures == 0:
		print("Paid shift passed: ramp travel, tip, pause, delivery IDs, recovery, five invoices, shift notices and grades.")
	quit(mini(_failures, 1))


func _check_notices() -> void:
	var shift := _game.shift
	shift.notice_posted.connect(func(kind: Shift.Notice) -> void:
		if kind == Shift.Notice.WARNING:
			_warnings += 1)
	# Carry Load 1 to its bay, lower it gently and back away.
	await _pick_up_first_load()
	var load := shift.loads[0]
	var shift_by: Vector3 = Shift.DROPS[0] - load.global_position
	shift_by.y = 0.0
	var truck_at: Vector3 = _game.truck.global_position + shift_by
	var load_pose := load.global_transform.translated(shift_by)
	_position_truck(truck_at, _game.truck.global_basis)
	load.global_transform = load_pose
	load.linear_velocity = Vector3.ZERO
	load.angular_velocity = Vector3.ZERO
	load.reset_physics_interpolation()
	_game.controls.brake = true
	await _steps(10)
	_game.controls.lift = -0.30
	await _steps(120)
	_game.controls.lift = 0.0
	_game.controls.brake = false
	_game.controls.drive = -0.30
	for step: int in 300:
		if _game.truck.position.z > load.position.z + 3.2:
			break
		await physics_frame
	_game.controls.drive = 0.0
	_game.controls.brake = true
	for step: int in 90:
		if shift.delivered == 1:
			break
		await physics_frame
	_game.controls.brake = false
	await _steps(2)
	var notice := shift.notice()
	_expect(shift.delivered == 1 and notice.get("text") == "Load 1 accepted · +C$80"
		and notice.get("kind") == Shift.Notice.GOOD,
		"An accepted load shows its pay as a good notice, got %s" % notice)
	_expect(shift.drops == 0, "Setting a load down in its bay is not a drop")
	_expect(notice.get("tag") == "Clean set-down",
		"A gentle set-down is tagged clean (impact %.2f, tag %s)" % [load.landing_impact, notice.get("tag")])
	_expect(shift.earned() == 80 and "C$80 earned" in _game.hud._clock.text,
		"The race header shows the running total, got %s" % _game.hud._clock.text)
	_expect(_game.hud._notice_panel.visible and _game.hud._notice_text.text == notice.get("text"),
		"The HUD shows the accepted notice")
	for window: Vector2i in [Vector2i(1000, 450), Vector2i(800, 450)]:
		root.size = window
		await _steps(4)
		await process_frame
		var panel: Rect2 = _game.hud._notice_panel.get_global_rect()
		for region: String in _game.controls._regions:
			var box: Rect2 = _game.controls._regions[region]
			box.position += _game.controls.global_position
			_expect(not _game.controls._region_enabled(region) or not panel.intersects(box),
				"The notice at %s leaves %s clear" % [window, region])

	# A hard drop still writes the load off.
	var dropped := shift.loads[4]
	dropped.position = Vector3(6.65, 2.2, -4.70)
	dropped.reset_physics_interpolation()
	dropped.sleeping = false
	await _steps(65)
	var written_off := shift._notices.filter(func(entry: Dictionary) -> bool:
		return entry.kind == Shift.Notice.LOSS and entry.text == "Load 5 written off")
	_expect(dropped.cargo_damaged and written_off.size() == 1, "A hard drop posts a loss notice")
	_expect(shift.earned() == 80 and shift.invoice.is_empty(), "A write-off leaves the running total alone")
	for step: int in 600:
		if shift.notice().is_empty():
			break
		await physics_frame
	_expect(shift.notice().is_empty(), "Notices clear after a few seconds")

	# A hard bump into a rack warns once, and a second bump straight after stays quiet.
	var warned := _warnings
	await _strike_rack()
	_expect(_warnings == warned + 1 and shift.notice().get("text") == "Watch the rack"
		and shift.notice().get("kind") == Shift.Notice.WARNING,
		"A rack strike shows one warning, got %d and %s" % [_warnings - warned, shift.notice()])
	await _strike_rack()
	_expect(_warnings == warned + 1 and _game.phase == Dispatch.Phase.RUNNING,
		"A second strike straight after stays quiet, got %d warnings" % (_warnings - warned))
	_expect(shift.contacts == 1, "Two strikes close together count as one hard contact, got %d" % shift.contacts)


func _check_grades() -> void:
	var graded := _game.shift.contract.duplicate(true)
	graded.merge({"terms": 1, "target": 300.0, "grade_bonus": [0, 0, 20, 60], "bonus_rate": 0, "bonus_cap": 60}, true)
	# The notice shift has a write-off and a rack strike, so it earns nothing.
	_game.shift.contract = graded
	_game.hud.pause_pressed.emit()
	_game.hud.clock_out_pressed.emit()
	await _steps(3)
	_expect_grade(0, 0, "A shift with a load missing earns no stars")
	_expect("Grade bonus  C$0" in _game.hud._clock.text and "Target  5:00" in _game.hud._clock.text
		and _game.hud._invoice_stars.visible and _game.hud._invoice_stars.stars == 0,
		"The invoice shows empty stars, the target and the grade bonus, got %s" % _game.hud._clock.text)

	await _next_shift()
	_expect(not _game.hud._invoice_stars.visible, "Stars hide during a shift")
	_game.shift.contract = graded
	_game.elapsed = 120.0
	await _deliver(0, 5)
	_expect_grade(3, 60, "A fast clean shift with no contacts earns three stars")
	_expect("Grade bonus  C$60" in _game.hud._clock.text and _game.hud._invoice_stars.stars == 3
		and not "Time bonus" in _game.hud._clock.text, "The invoice shows three stars and the grade bonus")

	await _next_shift()
	_game.shift.contract = graded
	_game.elapsed = 420.0
	await _deliver(0, 5)
	_expect_grade(2, 20, "A clean shift over the target earns two stars")

	# Lift Load 1, set it back down on its pickup and then deliver everything.
	await _next_shift()
	_game.shift.contract = graded
	await _pick_up_first_load()
	_game.controls.brake = true
	_game.controls.lift = -1.0
	await _steps(60)
	_game.controls.lift = 0.0
	_game.controls.drive = -0.3
	await _steps(40)
	_game.controls.drive = 0.0
	await _steps(10)
	_expect(_game.shift.drops == 1 and _game.shift.delivered == 0, "Setting a load down outside its bay counts as a drop")
	_game.elapsed = 120.0
	await _deliver(0, 5)
	_expect_grade(1, 0, "A fast shift with a recovered drop earns one star")

	await _next_shift()
	_game.shift.contract = graded
	await _strike_rack()
	_game.elapsed = 120.0
	await _deliver(0, 5)
	_expect_grade(1, 0, "A fast shift with a rack strike earns one star")


func _expect_grade(stars: int, bonus: int, description: String) -> void:
	var invoice: Dictionary = _game.shift.invoice
	_expect(_game.phase == Dispatch.Phase.FINISHED and invoice.get("stars") == stars and invoice.get("bonus") == bonus
		and invoice.get("target") == 300.0 and invoice.get("time") is float,
		"%s, got %s" % [description, invoice])


func _strike_rack() -> void:
	# Drive straight into the aisle end of East Rack 3.
	_position_truck(Vector3(3.2, 0.407, 2.4), Basis.IDENTITY)
	_game.controls.drive = 0.8
	await _steps(150)
	_game.controls.drive = 0.0
	await _steps(10)


func _check_ramp_restart() -> void:
	_stage_on_grade()
	_game.controls.lift = 1.0
	_game.controls.brake = true
	await _steps(30)
	_game.controls.lift = 0.0
	await _restart_uphill()
	_game.mast.reset()


func _check_loaded_ramp_restart() -> void:
	var load := _game.shift.loads[0]
	_game.controls.brake = true
	_game.controls.lift = -1.0
	_game.controls.tilt = 1.0
	await _steps(23)
	_game.controls.lift = 0.0
	_game.controls.tilt = 0.0
	await _steps(20)
	var pose: Transform3D = _game.truck.global_transform.affine_inverse() * load.global_transform
	_stage_on_grade()
	load.global_transform = _game.truck.global_transform * pose
	load.linear_velocity = Vector3.ZERO
	load.angular_velocity = Vector3.ZERO
	load.sleeping = false
	var park: Rect2 = _game.controls._regions.brake
	_set_parking_brake(park)
	await _steps(40)
	var parked_at: Vector3 = _game.truck.position
	await _steps(90)
	_expect(_game.controls.parking_brake and load.tine_truck == _game.truck
		and absf(_game.truck.position.z - parked_at.z) < 0.04,
		"The parking brake holds the truck and its 450 kg pallet on the ramp")
	_tap(park.get_center())
	await _restart_uphill()
	_expect(load.tine_truck == _game.truck and not load.cargo_damaged,
		"The 450 kg pallet stays on the forks through the incline restart")
	_position_truck(Vector3(0, 0.407, 5), Basis.IDENTITY)
	_game.mast.reset()


func _restart_uphill() -> void:
	_game.controls.brake = false
	await _steps(9)
	var start: Vector3 = _game.truck.position
	_expect(_game.truck.linear_velocity.z > 0.06, "Truck rolls back before uphill throttle is reapplied")
	var pedal: Rect2 = _game.controls._regions["drive"]
	var touch := InputEventScreenTouch.new()
	touch.position = pedal.position + pedal.size * Vector2(0.5, 0.27)
	touch.pressed = true
	_game.controls._input(touch)
	await _steps(150)
	_expect(_game.truck.position.z < start.z - 0.65 and _game.controls.drive > 0.0,
		"Uphill throttle gets the truck moving again after rollback (z %.2f to %.2f, brake %.2f, drive %.2f, effort %.2f, speed %.2f)" %
		[start.z, _game.truck.position.z, _game.controls.brake_amount, _game.controls.drive, _game.truck.drive_effort, _game.truck.linear_velocity.z])
	touch.pressed = false
	_game.controls._input(touch)


func _tap(point: Vector2) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = point
	touch.pressed = true
	_game.controls._input(touch)
	touch.pressed = false
	_game.controls._input(touch)


func _set_parking_brake(box: Rect2) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = box.get_center()
	touch.pressed = true
	_game.controls._input(touch)
	var slide := InputEventScreenDrag.new()
	slide.position = Vector2(box.end.x + 20.0, touch.position.y)
	_game.controls._input(slide)
	touch.position = slide.position
	touch.pressed = false
	_game.controls._input(touch)


func _stage_on_grade() -> void:
	var grade := atan2(-Shell.ROAD_Y, Shell.RAMP_END - Shell.DOCK.z)
	var z := lerpf(Shell.DOCK.z, Shell.RAMP_END, 0.55)
	_position_truck(Vector3(Shell.RAMP_X, 0.407 + Shell.ROAD_Y * 0.55, z), Basis(Vector3.RIGHT, grade))


func _check_ramp() -> void:
	_position_truck(Vector3(Shell.RAMP_X, 0.407 + Shell.ROAD_Y, 18.0), Basis.IDENTITY)
	_game.controls.lift = 1.0
	await _steps(32)
	_game.controls.lift = 0.0
	_game.controls.drive = 0.35
	var slope := 0.0
	for step: int in 750:
		await physics_frame
		slope = maxf(slope, _game.truck.global_basis.y.z)
		if _game.truck.position.z < 9.25:
			break
	_game.controls.drive = 0.0
	_expect(_game.truck.position.z < 9.25 and _game.truck.position.y > 0.33 and slope > 0.10
		and _game.phase == Dispatch.Phase.RUNNING,
		"Steady driving climbs from the court onto the warehouse slab (z %.2f, height %.2f, slope %.2f)" %
			[_game.truck.position.z, _game.truck.position.y, slope])
	_game.controls.drive = -0.30
	for step: int in 600:
		await physics_frame
		if _game.truck.position.z > 16.0:
			break
	_game.controls.drive = 0.0
	_expect(_game.truck.position.z > 16.0 and absf(_game.truck.position.y - Shell.ROAD_Y - 0.407) < 0.1
		and _game.phase == Dispatch.Phase.RUNNING, "The truck can reverse down into the court")
	_position_truck(_game.shift.contract.start, Basis.IDENTITY)
	_game.mast.reset()
	await _steps(15)


func _check_tip() -> void:
	# Start past the balance point and let gravity and the guard resolve the fall.
	var tilt := Basis(Vector3.FORWARD, deg_to_rad(85))
	_position_truck(Vector3(0, 0.75, 7.2), tilt)
	await _steps(135)
	_expect(_game.phase == Dispatch.Phase.FINISHED and _game.shift.invoice.get("reason") == "Truck tipped",
		"A truck beyond its balance point physically tips and settles the shift (phase %d, up %.2f)" %
			[_game.phase, _game.truck.global_basis.y.y])


func _check_mini_balance() -> void:
	var at := Vector3(0, 0.75, 7.2)
	_game.truck.apply_profile(Truck.STARTER)
	_position_truck(at, Basis(Vector3.BACK, deg_to_rad(12.0)))
	await _steps(145)
	_expect(_game.phase == Dispatch.Phase.RUNNING and _game.truck.global_basis.y.y > 0.98,
		"The Mini can recover from a shallow lean")

	_position_truck(at, Basis(Vector3.BACK, deg_to_rad(30.0)))
	await _steps(200)
	var up := _game.truck.global_basis.y.y
	_expect(_game.phase == Dispatch.Phase.FINISHED and _game.shift.invoice.get("reason") == "Truck tipped"
		and up > Truck.OVERTURNED_UP and up < Truck.STRANDED_UP,
		"A Mini stranded on the chassis settles as tipped (up %.2f)" % up)

	await _next_shift()
	_game.truck.apply_profile(Truck.STARTER)
	_position_truck(at, Basis(Vector3.BACK, deg_to_rad(75.0)))
	await _steps(165)
	_expect(_game.phase == Dispatch.Phase.FINISHED and _game.shift.invoice.get("reason") == "Truck tipped"
		and absf(_game.truck.global_basis.y.y) < 0.15, "A steep Mini roll finishes on the guard")


func _pick_up_first_load() -> void:
	var load := _game.shift.loads[0]
	_game.controls.drive = 0.33
	for step: int in 380:
		if _game.truck.position.z < load.position.z + 1.30:
			break
		await physics_frame
	_game.controls.drive = 0.0
	_game.controls.brake = true
	await _steps(25)
	_game.controls.lift = 1.0
	await _steps(43)
	_game.controls.lift = 0.0
	_game.controls.brake = false
	_expect(load.tine_truck == _game.truck and load.position.y > 0.15,
		"The player can approach and lift the first contract pallet with the manual forks")


func _position_truck(at: Vector3, basis: Basis) -> void:
	_game.truck.freeze = true
	_game.truck.global_transform = Transform3D(basis, at)
	_game.truck.linear_velocity = Vector3.ZERO
	_game.truck.angular_velocity = Vector3.ZERO
	_game.truck.reset_physics_interpolation()
	_game.truck.freeze = false
	_game.truck.sleeping = false


func _next_shift() -> void:
	_game.hud.dispatch_pressed.emit()
	await _steps(4)
	_game.hud.action_pressed.emit()
	await _steps(15)
	_expect(_game.phase == Dispatch.Phase.RUNNING and _game.shift.invoice.is_empty(),
		"A new shift starts with a clean ledger")


func _deliver(first: int, end: int) -> void:
	for index: int in range(first, end):
		_place(index, Shift.DROPS[index])
		await _steps(30)


func _place(index: int, bay: Vector3) -> void:
	Delivery.reset_body(_game.shift.loads[index], bay + Vector3.UP * 0.002, false)


func _expect_net(labour: int, bonus: int, charges: int, net: int, description: String) -> void:
	var invoice: Dictionary = _game.shift.invoice
	_expect(_game.phase == Dispatch.Phase.FINISHED and invoice.get("labour") == labour
		and invoice.get("bonus") == bonus and invoice.get("charges") == charges and invoice.get("net") == net,
		"%s, got %s" % [description, invoice])


func _steps(count: int) -> void:
	for step: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
