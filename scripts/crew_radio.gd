extends Control

const NAMES := ["Jo · Dispatch", "Wes · Holt Lifting", "Sal · Receiving", "Kim · Workshop", "Ed · Riverbend"]
const AMBER := Color("ffc749")
const MID := {
	7: "Good. Leave the stack room to settle.",
	10: "Save me a space at the coffee urn.",
	22: "The cooler crew can take it from here.",
	30: "You’re quicker than you look.",
	41: "Leave yourself room to turn around.",
	51: "I measured the gate. Twice.",
	52: "I’ve got my side. Take your time.",
	59: "I’ll tell the ship we’re nearly ready.",
	60: "The driver’s got the paperwork. One more to go.",
}


class Face extends Control:
	const INK := Color("172635")
	const SKIN := ["b76d47", "e2a572", "9e5c3c", "f0be8f", "d48d61"]
	const HAIR := ["33232b", "81462e", "dad4cb", "292135", "54362f"]
	const SHIRT := ["16a09b", "ba4836", "4782af", "e09b2a", "628044"]
	var who: int

	func _init(person: int, pixels: int) -> void:
		who = person
		mouse_filter = MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2.ONE * pixels
		size_flags_vertical = SIZE_SHRINK_CENTER
		size_flags_horizontal = SIZE_SHRINK_CENTER
		clip_contents = true

	func _disc(x: float, y: float, radius: float, colour: Color) -> void:
		draw_circle(Vector2(x, y), radius, colour, true, -1, true)

	func _stroke(a: Vector2, b: Vector2, colour: Color, width: float) -> void:
		draw_line(a, b, colour, width, true)

	func _draw() -> void:
		var scale_px := minf(size.x, size.y) / 100.0
		draw_set_transform(size / 2 - Vector2(50, 50) * scale_px, 0, Vector2.ONE * scale_px)
		var skin := Color(SKIN[who])
		var hair := Color(HAIR[who])
		var coat := Color(SHIRT[who])
		var cream := Color("ffedcf")
		_disc(50, 50, 49, coat.lightened(0.58))
		if who == 0:
			_disc(33, 22, 19, hair)
			_disc(69, 26, 21, hair)
		_disc(50, 45, 34, hair)
		_disc(50, 116, 44, INK)
		_disc(50, 117, 42, coat)
		draw_rect(Rect2(40, 68, 20, 17), skin.darkened(0.19))
		for x: int in [21, 79]:
			_disc(x, 52, 7, skin)
		_disc(50, 47, 28, skin)
		_disc(50, 57, 24, skin)
		if who in [1, 4]:
			draw_arc(Vector2(50, 54), 23, 0, PI, 24, hair, 9, true)
			_stroke(Vector2(39, 63), Vector2(61, 63), hair, 5)
		for x: int in [39, 61]:
			_disc(x, 50, 3, INK)
			_stroke(Vector2(x - 6, 43), Vector2(x + 5, 42 if who != 1 else 46), hair, 3)
		_stroke(Vector2(51, 50), Vector2(54, 58), skin.darkened(0.22), 4)
		draw_arc(Vector2(50, 59), 10, 0.62, 2.48, 12, cream if who in [1, 4] else INK, 3, true)
		for side: int in [-1, 1]:
			_stroke(Vector2(50 + side * 14, 82), Vector2(50, 96), cream, 4)
		match who:
			0:
				draw_arc(Vector2(50, 43), 34, PI, TAU, 32, INK, 6, true)
				for x: int in [16, 84]:
					_disc(x, 50, 9, INK)
					_disc(x, 50, 5, coat)
				_stroke(Vector2(16, 52), Vector2(34, 70), INK, 4)
				_disc(34, 70, 5, INK)
			1:
				draw_arc(Vector2(50, 33), 17, PI, TAU, 32, coat, 29, true)
				_stroke(Vector2(20, 31), Vector2(94, 33), INK, 7)
				_stroke(Vector2(53, 12), Vector2(53, 27), cream, 6)
			2:
				for x: int in [31, 46, 61, 72]:
					_disc(x, 20, 14, hair)
				for x: int in [38, 62]:
					draw_arc(Vector2(x, 50), 10, 0, TAU, 24, INK, 3, true)
				_stroke(Vector2(48, 49), Vector2(52, 49), INK, 3)
			3:
				draw_arc(Vector2(50, 33), 17, PI, TAU, 32, coat, 29, true)
				_stroke(Vector2(11, 33), Vector2(89, 33), coat, 9)
				_stroke(Vector2(50, 4), Vector2(50, 30), cream, 6)
				for x: int in [16, 84]:
					draw_rect(Rect2(x - 5, 41, 10, 22), INK)
			4:
				_disc(50, 10, 9, coat)
				draw_rect(Rect2(17, 22, 66, 15), coat)
				_stroke(Vector2(17, 31), Vector2(83, 31), cream, 4)


static func _person(mission: int) -> int:
	if mission in [10, 30, 52, 59]:
		return 1
	if mission in [2, 4, 7, 15, 21, 22, 24, 46, 48, 50, 58]:
		return 2
	if mission in [12, 16, 17, 23, 26, 27, 31, 34, 35, 37, 40, 41, 42, 57]:
		return 3
	if mission in [13, 28, 51]:
		return 4
	return 0


static func portrait(mission: int, pixels := 56) -> Control:
	return Face.new(_person(mission), pixels)


static func speaker(mission: int) -> String:
	return NAMES[_person(mission)]


static func response(receipt: Dictionary) -> String:
	var id: int = receipt.get("mission", 0)
	if not receipt.get("complete", false):
		return "We’ll keep the door open for another run."
	if receipt.get("replay", false):
		return "Another run in the book."
	if receipt.get("drops", 0) > 0:
		return "Good save. We got the whole order out."
	match id:
		1:
			return "Thanks for staying for the extra." if receipt.get("extra", false) else "First van loaded. You’re on the books."
		3:
			return "We put your sign up while you were out."
		10, 30:
			return "Coffee’s on me." if receipt.get("crew") == "won" else "Same time tomorrow?"
		11:
			return "Picked up the keys. Come see your new yard."
		51:
			return "Knew it would fit."
		52:
			return "We make a decent team."
		55:
			return "We won the bid. Port Mason’s ours."
		60:
			return "First shipment’s on its way. You opened the terminal."
	return ["Order signed for.", "I’ll take the next lane.", "Every piece accounted for.",
		"That’s the way to handle it.", "Right where I wanted it."][_person(id)]


var _game: Node
var _shift: Node
var _mission: int
var _card: PanelContainer
var _line: Label
var _remaining := 0.0
var _quiet := false
var _next_comment := ""
var _reacted := false


func setup(game: Node, job: Dictionary) -> void:
	_game = game
	_shift = game.shift
	_mission = job.get("mission", 0)
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if job.get("sandbox", false):
		queue_free()
		return
	_card = PanelContainer.new()
	add_child(_card)
	if game._radio:
		game._radio.follow_call(_card)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("142337f5")
	style.border_color = AMBER
	style.border_width_left = 4
	style.set_corner_radius_all(8)
	style.set_content_margin_all(7)
	_card.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_card.add_child(row)
	row.add_child(portrait(_mission, 48))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(words)
	var nameplate := Label.new()
	nameplate.text = speaker(_mission)
	nameplate.add_theme_font_size_override("font_size", 14)
	nameplate.add_theme_color_override("font_color", AMBER)
	words.add_child(nameplate)
	_line = Label.new()
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.add_theme_font_size_override("font_size", 16)
	words.add_child(_line)
	resized.connect(_fit)
	var skip := Button.new()
	skip.text = "×"
	skip.tooltip_text = "Dismiss radio"
	skip.custom_minimum_size.x = 42
	skip.flat = true
	skip.add_theme_font_size_override("font_size", 24)
	skip.pressed.connect(_dismiss)
	row.add_child(skip)
	var company: Dictionary = game.company_owner.company() if game.company_owner != null else {}
	var repeated: bool = game.get_meta("radio_mission", -1) == _mission
	game.set_meta("radio_mission", _mission)
	_quiet = repeated or job.get("replay", false) or _mission in company.get("done", [])
	var brief: String = job.get("brief", "")
	if not repeated:
		_say(brief)
	else:
		_card.hide()
	_next_comment = MID.get(_mission, "")
	if _mission == 30 and 10 in company.get("done", []):
		nameplate.text += " · Rematch"
		if "David and Goliath" in company.get("awards", []):
			_next_comment = "I still owe you coffee for that run in the Mini."


func _dismiss() -> void:
	_card.hide()
	_remaining = 0.0


func _fit() -> void:
	var width := minf(412, size.x * 0.61)
	_line.custom_minimum_size.x = maxf(140.0, width - 124.0)
	_line.size.x = _line.custom_minimum_size.x


func _say(line: String) -> void:
	_fit()
	_line.text = line
	_remaining = clampf(1.5 + line.length() / 14.0, 3.5, 7.5) if not line.is_empty() else 0.0
	_card.hide()


func _process(delta: float) -> void:
	if not is_instance_valid(_shift) or _game.shift != _shift:
		queue_free()
		return
	var hud = _game.hud
	if get_tree().paused or not hud._race_header.visible:
		_card.hide()
		return
	if _mission == 1 and _game._first_lift:
		_dismiss()
		return
	if not _quiet and not _reacted and _game.elapsed > 5.0:
		if _shift.drops > 0:
			_reacted = true
			_say("The load’s down. Take a moment to line up again.")
		elif _shift.delivered > 0 and not _next_comment.is_empty():
			_reacted = true
			_say(_next_comment)
	var busy: bool = hud._notice_panel.visible or hud._rush_panel.visible or hud._dock_stamp.visible
	var controls = _game.controls
	if busy or absf(controls.lift) > 0.01 or absf(controls.tilt) > 0.01:
		_card.hide()
		return
	if _remaining <= 0.0:
		_card.hide()
		return
	_remaining -= delta
	_card.position = Vector2(hud._race_header.global_position.x,
		hud._race_header.get_global_rect().end.y + 5) - global_position
	_card.size = Vector2(minf(412, size.x * 0.61), 0)
	_card.visible = _card.position.y + _card.size.y < controls._regions.steer.position.y
