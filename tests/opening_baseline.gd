extends SceneTree

# Repeat the original Cedar layout without opening a career or rolling the daily board.
const MAIN := preload("res://scenes/main.tscn")
const Dispatch := preload("res://scripts/dispatch.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Shift := preload("res://scripts/paid_shift.gd")
const Economy := preload("res://scripts/career_economy.gd")

var _game: Dispatch
var _failures := 0
var _warnings := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(800, 450)
	_game = MAIN.instantiate()
	_game.options_path = "user://opening-baseline-%d.cfg" % Time.get_ticks_usec()
	root.add_child(_game)
	await _steps(3)
	_game.hud.action_pressed.emit()
	await _steps(20)
	var shift := _game.shift
	_expect(shift.contract.id == "morning_receiving" and shift.load_count() == 5, "Cedar receiving")
	# The original authored job is ungraded. Use the same grade overlay as paid_shift.gd.
	var graded := shift.contract.duplicate(true)
	graded.merge({"terms": 1, "target": 300.0, "grade_bonus": [0, 0, 20, 60]}, true)
	print("Start: ", _game.truck.position, " profile ", _game.truck.profile_index,
		" cab ", _game.camera_rig.in_cab, " goal ", _game.hud._objective.text)
	var bay: Vector3 = shift.contract.drops[0]
	var offset := shift.bay_half().x - shift.loads[0].load_footprint().x * 0.5 + 0.10
	# Keep the centre inside while one edge protrudes 10 cm.
	await _place(bay + Vector3.RIGHT * offset)
	_expect(shift.delivered == 0 and shift.earned() == 0, "Overhanging edge cannot earn pay")
	print("Off centre: ", _game.hud._objective.text)
	await _place(bay)
	_expect(shift.delivered == 1 and shift.earned() == 80, "Centred first load earns C$80")
	_expect(Economy.grade(graded, 5, shift.drops, 120.0, shift.contacts) == 3, "Clean grade")
	shift.notice_posted.connect(func(kind: Shift.Notice) -> void:
		if kind == Shift.Notice.WARNING:
			_warnings += 1)
	_expect(not shift.notice().is_empty(), "Delivery notice is still visible")
	shift.warn("rack")
	_expect(shift.contacts == 1 and Economy.grade(graded, 5, shift.drops, 120.0, shift.contacts) == 1,
		"Hard contact affects the grade even during another notice")
	print("Contact: ", shift.notice(), " warnings immediately posted ", _warnings)
	await _place(bay + Vector3.RIGHT * offset)
	_expect(shift.delivered == 0 and shift.earned() == 0, "Displacing accepted stock removes the credit")
	print("Displaced: ", _game.hud._objective.text, " notice ", shift.notice())
	await _place(bay)
	_expect(shift.delivered == 1 and shift.earned() == 80, "Replacing stock pays exactly once")
	var options := _game.options_path
	_game.queue_free()
	await process_frame
	if FileAccess.file_exists(options):
		DirAccess.remove_absolute(options)
	print("Cedar placement baseline failures: ", _failures)
	quit(mini(_failures, 1))


func _place(at: Vector3) -> void:
	Delivery.reset_body(_game.shift.loads[0], at + Vector3.UP * 0.002, false)
	await _steps(35)


func _steps(count: int) -> void:
	for step: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
