extends Control

signal camera_toggle
signal look_drag(motion: Vector2)

const BUTTON_COLOUR := Color(0.07, 0.13, 0.16, 0.85)
const ACTIVE_COLOUR := Color(0.13, 0.37, 0.42, 0.96)
const TEXT_COLOUR := Color(0.98, 0.94, 0.85)
const WARNING_COLOUR := Color(0.57, 0.15, 0.10, 0.96)
const TruckFeedback := preload("res://scripts/truck_feedback.gd")
const ScreenInsets := preload("res://scripts/screen_insets.gd")

var driving_enabled := true
var drive := 0.0
var brake := false
var steer := 0.0
var looking_back := false
var lift := 0.0
var tilt := 0.0
var fork_controls := false
var fork_status := ""
var cab_view := false
var fork_cues := PackedVector2Array()
var sound_enabled := true
var stability_warning := false:
	set(value):
		if stability_warning != value:
			stability_warning = value
			queue_redraw()

var _keys := {}
var _touches := {}
var _regions := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout)
	_layout()
	add_child(TruckFeedback.new())


func _layout() -> void:
	var insets := ScreenInsets.get_insets(size)
	var unit := clampf((size.x - insets.x - insets.z) / 450.0, 0.65, 1.4)
	var bottom := size.y - insets.w - 21.0 * unit
	var right := size.x - insets.z
	_regions = {
		"steer": Rect2(Vector2(insets.x + 16 * unit, bottom - 82 * unit), Vector2(155, 82) * unit),
		"drive": Rect2(Vector2(right - 120 * unit, bottom - 153 * unit), Vector2(104, 153) * unit),
		"view": Rect2(Vector2(insets.x + 16 * unit, bottom - 142 * unit), Vector2(74, 49) * unit),
		"back": Rect2(Vector2(insets.x + 97 * unit, bottom - 142 * unit), Vector2(74, 49) * unit),
		"lift": Rect2(Vector2(right - 272 * unit, bottom - 219 * unit), Vector2(70, 56) * unit),
		"tilt": Rect2(Vector2(right - 195 * unit, bottom - 219 * unit), Vector2(70, 56) * unit),
	}
	clear_held()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		_layout()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		clear_held()


func clear_held() -> void:
	_touches.clear()
	_keys.clear()
	_update_actions()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key: int = event.physical_keycode
		if key == KEY_C and event.pressed and not event.echo:
			camera_toggle.emit()
		_keys[key] = event.pressed
		_update_actions()
	elif event is InputEventScreenTouch:
		if not event.pressed or event.canceled:
			_touches.erase(event.index)
		else:
			var region := _region_at(event.position)
			if region == "view":
				camera_toggle.emit()
			elif region != "":
				_touches[event.index] = {"region": region, "position": event.position}
		_update_actions()
	elif event is InputEventScreenDrag and _touches.has(event.index):
		var touch: Dictionary = _touches[event.index]
		touch.position = event.position
		if touch.region == "look":
			look_drag.emit(event.relative)
		_update_actions()
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0:
		look_drag.emit(event.relative)


func _region_at(point: Vector2) -> String:
	for region: String in _regions:
		if not fork_controls and (region == "lift" or region == "tilt"):
			continue
		if _regions[region].has_point(point):
			for touch: Dictionary in _touches.values():
				if touch.region == region:
					return ""
			return region
	if point.y > size.y * 0.23 and point.y < _regions.drive.position.y - 75.0:
		return "look"
	return ""


func _held(key: int) -> bool:
	return _keys.get(key, false)


func _update_actions() -> void:
	steer = float(_held(KEY_D) or _held(KEY_RIGHT)) - float(_held(KEY_A) or _held(KEY_LEFT))
	drive = float(_held(KEY_W) or _held(KEY_UP)) - float(_held(KEY_S) or _held(KEY_DOWN))
	brake = _held(KEY_SPACE)
	looking_back = _held(KEY_B)
	lift = float(_held(KEY_E)) - float(_held(KEY_Q))
	tilt = float(_held(KEY_R)) - float(_held(KEY_F))
	for touch: Dictionary in _touches.values():
		var region: String = touch.region
		if region == "look":
			continue
		var rect: Rect2 = _regions[region]
		var point: Vector2 = (touch.position - rect.position) / rect.size
		match region:
			"steer":
				steer = clampf((point.x - 0.5) * 3.2, -1.0, 1.0)
			"drive":
				brake = point.y >= 0.33 and point.y < 0.67
				if brake:
					drive = 0.0
				elif point.y < 0.33:
					drive = clampf((0.33 - point.y) / 0.28, 0.15, 1.0)
				else:
					drive = -clampf((point.y - 0.67) / 0.28, 0.15, 1.0)
			"back":
				looking_back = true
			"lift":
				lift = 1.0 if point.y < 0.5 else -1.0
			"tilt":
				tilt = 1.0 if point.y < 0.5 else -1.0
	if not driving_enabled:
		drive = 0.0
		steer = 0.0
		brake = true
	if not driving_enabled or not fork_controls:
		lift = 0.0
		tilt = 0.0
	queue_redraw()


func _draw() -> void:
	if _regions.is_empty():
		return
	var font := ThemeDB.fallback_font
	_draw_button(_regions.steer, "‹       ›", steer != 0.0, font)
	var pedal: Rect2 = _regions.drive
	var band := pedal.size.y / 3.0
	_draw_button(Rect2(pedal.position, Vector2(pedal.size.x, band)), "Go", drive > 0.0, font)
	_draw_button(Rect2(pedal.position + Vector2(0, band), Vector2(pedal.size.x, band)), "Brake", brake, font)
	_draw_button(Rect2(pedal.position + Vector2(0, band * 2), Vector2(pedal.size.x, band)), "Reverse", drive < 0.0, font)
	_draw_button(_regions.view, "View", false, font)
	_draw_button(_regions.back, "Back", looking_back, font)
	if stability_warning:
		var warning := Rect2(_regions.steer.position.x, _regions.lift.position.y - 30, _regions.steer.size.x, 26)
		_draw_button(warning, "Low stability", false, font, 15, WARNING_COLOUR)
	if fork_controls:
		_draw_rocker(_regions.lift, "Lift", lift, font)
		_draw_rocker(_regions.tilt, "Tilt", tilt, font)
		if not fork_status.is_empty():
			var label := Rect2(_regions.lift.position - Vector2(0, 30), Vector2(147, 26))
			_draw_button(label, fork_status, false, font, 15)
		if cab_view:
			for point: Vector2 in fork_cues:
				if point.y < _regions.lift.position.y - 32.0:
					draw_line(point - Vector2(5, 5), point + Vector2(5, -5), TEXT_COLOUR, 2.0)


func _draw_rocker(rect: Rect2, title: String, axis: float, font: Font) -> void:
	var half := Vector2(rect.size.x, rect.size.y * 0.5)
	_draw_button(Rect2(rect.position, half), title + " ↑", axis > 0.0, font, 14)
	_draw_button(Rect2(rect.position + Vector2(0, half.y), half), title + " ↓", axis < 0.0, font, 14)


func _draw_button(rect: Rect2, title: String, active: bool, font: Font, font_size: int = 18,
	background: Color = BUTTON_COLOUR) -> void:
	var outline := rect.grow(-1.0)
	draw_rect(outline, ACTIVE_COLOUR if active else background)
	var scaled_size := maxi(10, roundi(font_size * clampf(size.x / 450.0, 0.65, 1.4)))
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, scaled_size).x
	var baseline := (font.get_ascent(scaled_size) - font.get_descent(scaled_size)) * 0.5
	draw_string(font, rect.get_center() + Vector2(-width * 0.5, baseline), title, HORIZONTAL_ALIGNMENT_LEFT, -1, scaled_size, TEXT_COLOUR)
