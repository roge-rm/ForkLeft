extends Control

signal camera_toggle
signal look_drag_started
signal look_drag(motion: Vector2)
signal look_drag_ended
signal look_snap_cancelled
signal look_straight

const BUTTON_COLOUR := Color(0.11, 0.20, 0.34, 0.86)
const UTILITY_COLOUR := Color(0.11, 0.20, 0.34, 0.76)
const ACTIVE_COLOUR := Color(0.20, 0.34, 0.54)
const TEXT_COLOUR := Color("EFE8D6")
const STICK_RAIL := Color(0.94, 0.91, 0.84, 0.44)
const ENAMEL := Color("E8B923")
const PUCK_INK := Color("23395B")
const SWITCH_SLOT := Color("121D2E")
const BRAKE_COLOUR := Color("F26B1D")
const WARNING_COLOUR := Color(0.57, 0.15, 0.10, 0.96)
const FORK_READOUT_TIME := 1.5
const MAST_SWITCHES := ["lift", "tilt"]
const VIEW_BUTTONS := ["back", "front", "camera", "snap"]
const DRIVE_TRAVEL := 0.30
const DRIVE_LOCK_MARGIN := 8.0
const PARK_SLIDE_MARGIN := 12.0
const PARK_SLIDE_TRAVEL := 30.0
const ATTACHMENT_TRAVEL := 0.24
const MAST_TRAVEL := 0.37
const STICK_DEADZONE := 0.06
const STOP_SPEED := 0.06
const Handling := preload("res://scripts/handling.gd")
const TruckFeedback := preload("res://scripts/truck_feedback.gd")
const ScreenInsets := preload("res://scripts/screen_insets.gd")

@onready var _truck: RigidBody3D = $"../Truck"
@onready var _mast = $"../Truck/MastMount"

var handling := Handling.read(ConfigFile.new())
var _last_pulse := -1000
var driving_enabled := true
var drive := 0.0
var brake_amount := 0.0
var brake := false:
	set(value):
		brake = value
		brake_amount = float(value)
var parking_brake := false
var steer := 0.0
var looking_back := false:
	set(value):
		if looking_back != value:
			looking_back = value
			look_straight.emit()
var snap_back := false
var lift := 0.0
var tilt := 0.0
var fork_shift := 0.0
var fork_spread := 0.0
var reach := 0.0
var fork_controls := false
var fork_status := ""
var cab_view := false
var fork_cues := PackedVector2Array()
var sound_enabled := true
## Control region to outline for Orientation, or empty for none.
var highlight := "":
	set(value):
		if highlight != value:
			highlight = value
			queue_redraw()
var stability_warning := false:
	set(value):
		if stability_warning != value:
			stability_warning = value
			queue_redraw()

## A fresh press of any of these lets a held speed go.
const DRIVE_KEYS := [KEY_W, KEY_S, KEY_UP, KEY_DOWN]

var _keys := {}
var _touches := {}
var _regions := {}
var _race_hud_visible := true
var _rear_latched := false
var _readout_remaining := 0.0
var _plates := {}
var _touch_margin := 0.0
var _control_scale := 1.0
var _steer_puck := 0.0
var _drive_puck := 0.0
var _drive_request := 0.0
var _locked_drive := 0.0
var _service_brake := false
var _park_waits_for_neutral := false
var _spreader_request := false


func _ready() -> void:
	if "options_path" in get_parent():
		var options := ConfigFile.new()
		options.load(get_parent().options_path)
		handling = Handling.read(options)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for colour: Color in [BUTTON_COLOUR, UTILITY_COLOUR, ACTIVE_COLOUR, WARNING_COLOUR,
			ENAMEL, TEXT_COLOUR, SWITCH_SLOT, BRAKE_COLOUR]:
		var plate := StyleBoxFlat.new()
		plate.bg_color = colour
		plate.set_corner_radius_all(8)
		_plates[colour] = plate
	resized.connect(update_layout)
	update_layout()
	add_child(TruckFeedback.new())


func pulse(milliseconds: int) -> void:
	var now := Time.get_ticks_msec()
	if not driving_enabled or handling.vibration == 0 or now - _last_pulse < 135:
		return
	_last_pulse = now
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(milliseconds, 0.38 if handling.vibration == 1 else 1.0)


func update_layout() -> void:
	var insets := ScreenInsets.get_insets(size)
	var safe_width := size.x - insets.x - insets.z
	var safe_height := size.y - insets.y - insets.w
	var unit := clampf(minf(safe_width / 720.0, safe_height / 450.0), 0.65, 1.2)
	_control_scale = unit
	_touch_margin = 12.0 * unit
	var bottom := size.y - insets.w - 16.0 * unit
	var left := insets.x + 16.0 * unit
	var right := size.x - insets.z - 16.0 * unit
	var gap := 6.0 * unit
	var row_height := 48.0 * unit
	var footer_top := bottom - row_height
	var brake_top := footer_top - gap - row_height
	var steer_top := brake_top - gap - 72.0 * unit
	var drive_top := bottom - 148.0 * unit
	var steer_width := 184.0 * unit
	var drive_width := 136.0 * unit
	var drive_left := right - drive_width
	var rocker_width := (drive_width - gap) * 0.5
	var rocker_height := 120.0 * unit
	var mast_top := drive_top - gap - rocker_height
	var attachment_top := mast_top - gap - 76.0 * unit
	_regions = {
		"steer": Rect2(left, steer_top, steer_width, 72.0 * unit),
		"brake": Rect2(left, brake_top, steer_width, row_height),
		"drive": Rect2(drive_left, drive_top, drive_width, bottom - drive_top),
		"lift": Rect2(drive_left, mast_top, rocker_width, rocker_height),
		"tilt": Rect2(drive_left + rocker_width + gap, mast_top, rocker_width, rocker_height),
		"locks": Rect2(drive_left + rocker_width + gap, mast_top, rocker_width, rocker_height),
		"attachment": Rect2(drive_left, attachment_top, drive_width, 76.0 * unit),
	}
	var view_width := steer_width / VIEW_BUTTONS.size()
	for index: int in VIEW_BUTTONS.size():
		_regions[VIEW_BUTTONS[index]] = Rect2(left + index * view_width, footer_top, view_width, row_height)
	clear_held()


func set_race_hud_visible(shown: bool) -> void:
	if _race_hud_visible != shown:
		_race_hud_visible = shown
		if not shown:
			clear_held()
		queue_redraw()


func _process(delta: float) -> void:
	if not highlight.is_empty() and _race_hud_visible:
		queue_redraw()
	if not _race_hud_visible or not fork_controls:
		return
	if lift != 0.0 or tilt != 0.0 or reach != 0.0:
		if _readout_remaining <= 0.0:
			queue_redraw()
		_readout_remaining = FORK_READOUT_TIME
	elif _readout_remaining > 0.0:
		_readout_remaining = maxf(0.0, _readout_remaining - delta)
		if _readout_remaining == 0.0:
			queue_redraw()


func _physics_process(_delta: float) -> void:
	# Keep checking speed while the stick is held through a stop.
	if _drive_request != 0.0:
		var was_braking := brake
		_update_drive()
		if brake != was_braking:
			queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		update_layout()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		clear_held()


func clear_held() -> void:
	_spreader_request = false
	_touches.clear()
	_keys.clear()
	look_snap_cancelled.emit()
	_locked_drive = 0.0
	_rear_latched = false
	_readout_remaining = 0.0
	_update_actions()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key: int = event.physical_keycode
		if event.pressed and not event.echo:
			if key == KEY_C:
				camera_toggle.emit()
			elif key == KEY_P and driving_enabled:
				_toggle_parking_brake()
			elif key == KEY_K and driving_enabled and _has_spreader():
				_spreader_request = true
			elif key == KEY_H and driving_enabled:
				_toggle_key_lock()
			elif key in DRIVE_KEYS or key == KEY_SPACE:
				_cancel_drive_lock()
		_keys[key] = event.pressed
		_update_actions()
	elif event is InputEventScreenTouch:
		if not event.pressed or event.canceled:
			var touch: Dictionary = _touches.get(event.index, {})
			if event.canceled:
				_locked_drive = 0.0
				if touch.get("region") == "look":
					look_snap_cancelled.emit()
			else:
				if touch.get("region") == "look":
					look_drag_ended.emit()
				elif touch.get("release_park", false) and parking_brake and _regions.brake.has_point(event.position):
					_toggle_parking_brake()
				else:
					_end_tap(touch.get("region", ""), event.position)
			_touches.erase(event.index)
			_resume_waiting_touches()
		elif driving_enabled:
			var region := _region_at(event.position)
			if region != "" and _region_is_free(region, event.index):
				if region == "drive":
					_locked_drive = 0.0
				elif region == "brake":
					_cancel_drive_lock()
				elif region == "look":
					look_drag_started.emit()
				_touches[event.index] = {"region": region, "position": event.position}
				if region == "brake":
					_touches[event.index].brake_start_x = event.position.x
					_touches[event.index].release_park = parking_brake
		_update_actions()
	elif event is InputEventScreenDrag and _touches.has(event.index):
		var touch: Dictionary = _touches[event.index]
		if touch.region == "look":
			look_drag.emit(event.relative)
		elif touch.region == "drive" and _lock_drive_at_side(touch, event.position):
			_touches.erase(event.index)
		elif touch.region == "brake":
			if _park_at_brake_edge(touch, event.position):
				_toggle_parking_brake()
				_touches.erase(event.index)
			elif not _regions.brake.has_point(event.position):
				touch.erase("release_park")
		elif touch.region in MAST_SWITCHES:
			for region: String in MAST_SWITCHES:
				if _region_enabled(region) and _regions[region].grow(-_touch_margin * 0.35).has_point(event.position):
					if _region_is_free(region, event.index):
						touch.region = region
						touch.erase("blocked_region")
					else:
						touch.blocked_region = region
					break
		touch.position = event.position
		_update_actions()
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0:
		look_drag.emit(event.relative)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			look_drag_started.emit()
		else:
			look_drag_ended.emit()


func _lock_drive_at_side(touch: Dictionary, point: Vector2) -> bool:
	if brake or _park_waits_for_neutral:
		touch.erase("drive_exit_side")
		return false
	var box: Rect2 = _regions.drive
	var side := -1 if point.x < box.position.x else (1 if point.x >= box.end.x else 0)
	if side == 0 or point.y < box.position.y or point.y >= box.end.y:
		touch.erase("drive_exit_side")
		return false
	var edge := box.position.x if side < 0 else box.end.x
	var previous: Vector2 = touch.position
	if box.has_point(previous) and _drive_request != 0.0:
		var crossing_y := lerpf(previous.y, point.y, inverse_lerp(previous.x, point.x, edge))
		var request := -_stick_axis((crossing_y - box.position.y) / box.size.y, DRIVE_TRAVEL)
		if signf(request) == signf(_drive_request):
			touch.drive_exit_side = side
			touch.drive_exit_request = request
	if touch.get("drive_exit_side", 0) != side or absf(point.x - edge) < DRIVE_LOCK_MARGIN * _control_scale:
		return false
	_locked_drive = touch.drive_exit_request
	pulse(18)
	return true


func _end_tap(region: String, point: Vector2) -> void:
	if _region_at(point) != region:
		return
	match region:
		"locks":
			if driving_enabled:
				_spreader_request = true
		"back":
			_rear_latched = true
			look_straight.emit()
		"front":
			_rear_latched = false
			look_straight.emit()
		"camera":
			camera_toggle.emit()
		"snap":
			snap_back = not snap_back
			if not snap_back:
				look_snap_cancelled.emit()


func _park_at_brake_edge(touch: Dictionary, point: Vector2) -> bool:
	var box: Rect2 = _regions.brake
	if parking_brake or point.x < box.end.x or point.y < box.position.y or point.y >= box.end.y:
		touch.erase("park_exit")
		return false
	if box.has_point(touch.position):
		touch.park_exit = true
	return (touch.get("park_exit", false) and point.x >= box.end.x + PARK_SLIDE_MARGIN * _control_scale
		and point.x - float(touch.brake_start_x) >= PARK_SLIDE_TRAVEL * _control_scale)


func _toggle_parking_brake() -> void:
	parking_brake = not parking_brake
	pulse(18)
	_park_waits_for_neutral = not parking_brake
	_cancel_drive_lock()


## H while driving with W or S holds that speed, H again lets it go.
func _toggle_key_lock() -> void:
	if drive_locked():
		_cancel_drive_lock()
	elif not brake and not _park_waits_for_neutral and _drive_request != 0.0:
		_locked_drive = _drive_request


## True while a slide off the drive stick or the H key holds the speed.
func drive_locked() -> bool:
	return _locked_drive != 0.0


func _cancel_drive_lock() -> void:
	_locked_drive = 0.0
	for touch: Dictionary in _touches.values():
		touch.erase("drive_exit_side")


func _region_at(point: Vector2) -> String:
	var nearest := ""
	var shortest := _touch_margin * _touch_margin
	for region: String in _regions:
		if not _region_enabled(region):
			continue
		var rect: Rect2 = _regions[region]
		if rect.has_point(point):
			return region
		var distance := point.distance_squared_to(point.clamp(rect.position, rect.end))
		if distance < shortest:
			shortest = distance
			nearest = region
	if nearest != "":
		return nearest
	if point.y > size.y * 0.16:
		return "look"
	return ""


func _region_enabled(region: String) -> bool:
	if region == "locks":
		return fork_controls and _has_spreader()
	if region == "tilt" and _has_spreader():
		return false
	if region == "attachment":
		return fork_controls and (_has_side_shift() or _has_fork_spacing() or _has_reach())
	return fork_controls or region not in MAST_SWITCHES


func service_braking() -> bool:
	return _service_brake


func consume_spreader_request() -> bool:
	var requested := _spreader_request
	_spreader_request = false
	return requested


func _has_spreader() -> bool:
	return is_instance_valid(_mast) and _mast.spreader != null


func _has_side_shift() -> bool:
	return is_instance_valid(_mast) and _mast.shift_limit > 0.0


func _has_fork_spacing() -> bool:
	return is_instance_valid(_mast) and _mast.spacing_limits.x < _mast.spacing_limits.y


func _has_reach() -> bool:
	return is_instance_valid(_mast) and _mast.reach_limit > 0.0


func _region_is_free(region: String, index: int) -> bool:
	for finger: int in _touches:
		if finger != index and _touches[finger].region == region:
			return false
	return true


func _resume_waiting_touches() -> void:
	for index: int in _touches:
		var touch: Dictionary = _touches[index]
		var region: String = touch.get("blocked_region", "")
		if region != "" and _regions[region].has_point(touch.position) and _region_is_free(region, index):
			touch.region = region
			touch.erase("blocked_region")


func _held(key: int) -> bool:
	return _keys.get(key, false)


func _update_actions() -> void:
	steer = float(_held(KEY_D) or _held(KEY_RIGHT)) - float(_held(KEY_A) or _held(KEY_LEFT))
	var forward_key := _held(KEY_W) or _held(KEY_UP)
	var reverse_key := _held(KEY_S) or _held(KEY_DOWN)
	_service_brake = _held(KEY_SPACE)
	if _service_brake:
		_locked_drive = 0.0
	_drive_request = float(forward_key) - float(reverse_key) if forward_key or reverse_key else _locked_drive
	_steer_puck = steer
	lift = float(_held(KEY_E)) - float(_held(KEY_Q))
	tilt = float(_held(KEY_F)) - float(_held(KEY_R))
	fork_shift = float(_held(KEY_L)) - float(_held(KEY_J))
	fork_spread = float(_held(KEY_I)) - float(_held(KEY_K))
	reach = float(_held(KEY_U)) - float(_held(KEY_O))
	var has_reach := _has_reach()
	for touch: Dictionary in _touches.values():
		var region: String = touch.region
		if region == "look" or region in VIEW_BUTTONS or touch.has("blocked_region"):
			continue
		var rect: Rect2 = _regions[region]
		var point: Vector2 = (touch.position - rect.position) / rect.size
		match region:
			"steer":
				_steer_puck = _stick_axis(point.x, DRIVE_TRAVEL)
				steer = _steer_puck * lerpf(0.62, 1.0, absf(_steer_puck))
			"drive":
				_drive_request = -_stick_axis(point.y, DRIVE_TRAVEL)
			"brake":
				_service_brake = true
			"lift":
				lift = _rocker_axis(point.y)
			"tilt":
				tilt = -_rocker_axis(point.y)
			"attachment":
				var adjustment := _attachment_axes(touch, point)
				fork_shift = adjustment.x
				if has_reach:
					reach = -adjustment.y
				else:
					fork_spread = -adjustment.y
	if not driving_enabled:
		_drive_request = 0.0
		steer = 0.0
		_steer_puck = 0.0
	if not driving_enabled or not fork_controls:
		lift = 0.0
		tilt = 0.0
	if not driving_enabled or not fork_controls or not _has_side_shift():
		fork_shift = 0.0
	if not driving_enabled or not fork_controls or not _has_fork_spacing():
		fork_spread = 0.0
	if not driving_enabled or not fork_controls or not has_reach:
		reach = 0.0
	if is_zero_approx(_drive_request):
		_park_waits_for_neutral = false
	_drive_puck = -_drive_request
	_update_drive()
	queue_redraw()


func _attachment_axes(touch: Dictionary, point: Vector2) -> Vector2:
	var input := Vector2(_stick_axis(point.x, ATTACHMENT_TRAVEL) if _has_side_shift() else 0.0,
		_stick_axis(point.y, ATTACHMENT_TRAVEL) if _has_fork_spacing() or _has_reach() else 0.0)
	var axis: Vector2 = touch.get("axis", Vector2.ZERO)
	if axis == Vector2.ZERO and maxf(absf(input.x), absf(input.y)) > 0.12:
		axis = Vector2.RIGHT if absf(input.x) >= absf(input.y) else Vector2.DOWN
		touch.axis = axis
	return input * axis


func _update_drive() -> void:
	var was_forward := drive > 0.0
	var pressure := 0.0
	if not driving_enabled or _service_brake or parking_brake:
		pressure = 1.0
	elif not _park_waits_for_neutral and _drive_request != 0.0:
		var heading := -_truck.global_basis.z
		var forward := Vector3(heading.x, 0.0, heading.z).normalized()
		var speed := _truck.linear_velocity.dot(forward)
		if speed * signf(_drive_request) < -STOP_SPEED:
			pressure = absf(_drive_request)
	brake = pressure > 0.0
	brake_amount = pressure
	drive = 0.0 if brake or _park_waits_for_neutral else Handling.drive_axis(_drive_request, handling.soft_drive)
	if drive > 0.0 and not was_forward:
		_rear_latched = false
	looking_back = _held(KEY_B) or _rear_latched


func _stick_axis(position: float, travel: float) -> float:
	var offset := clampf((position - 0.5) / travel, -1.0, 1.0)
	return signf(offset) * clampf(inverse_lerp(STICK_DEADZONE, 1.0, absf(offset)), 0.0, 1.0)


func _rocker_axis(position: float) -> float:
	var axis := -_stick_axis(position, MAST_TRAVEL)
	return axis * lerpf(0.32, 1.0, absf(axis))


func _draw() -> void:
	if _regions.is_empty() or not _race_hud_visible:
		return
	var font := ThemeDB.fallback_font
	_draw_stick(_regions.steer, Vector2(_steer_puck, 0), Vector2.RIGHT, DRIVE_TRAVEL, ENAMEL, "", "", font)
	_draw_stick(_regions.drive, Vector2(0, _drive_puck), Vector2.DOWN, DRIVE_TRAVEL,
		BRAKE_COLOUR if brake else ENAMEL, "FWD", "REV", font)
	_draw_brake(font)
	if _locked_drive != 0.0:
		var drive_box: Rect2 = _regions.drive
		draw_rect(drive_box, ENAMEL, false, 2.0 * _control_scale)
		_draw_caption(Rect2(drive_box.position + Vector2(0, 26) * _control_scale,
			Vector2(46, 20) * _control_scale), "LOCKED", font, 10, ENAMEL)
	_draw_view_buttons()
	if stability_warning:
		var warning := Rect2(_regions.steer.position - Vector2(0, 32) * _control_scale,
			Vector2(_regions.steer.size.x, 26 * _control_scale))
		_draw_button(warning, "Unstable load", false, font, 15, WARNING_COLOUR)
	if fork_controls:
		_draw_switch(_regions.lift, "Lift", lift, font)
		if _has_spreader():
			var state: String = _mast.spreader.status()
			_draw_button(_regions.locks, state, state != "Open", font, 16)
		else:
			_draw_switch(_regions.tilt, "Tilt", -tilt, font)
		var has_attachment := _region_enabled("attachment")
		var fork_top: float = _regions.attachment.position.y if has_attachment else _regions.lift.position.y
		if has_attachment:
			var shift := _has_side_shift()
			var has_reach := _has_reach()
			var pad: Rect2 = _regions.attachment
			_draw_stick(pad, Vector2(fork_shift, -reach if has_reach else -fork_spread),
				Vector2(float(shift), float(has_reach or _has_fork_spacing())), ATTACHMENT_TRAVEL, ENAMEL,
				"EXTEND" if has_reach else "WIDER", "RETRACT" if has_reach else "NARROWER", font)
			if shift:
				_draw_caption(Rect2(pad.position + pad.size * Vector2(0.04, 0.58),
					pad.size * Vector2(0.29, 0.18)), "SHIFT", font, 10)
		var label := Rect2()
		if _readout_remaining > 0.0 and not fork_status.is_empty():
			var width: float = _regions.attachment.size.x
			label = Rect2(_regions.lift.position.x - width - 6 * _control_scale, fork_top,
				width, 26 * _control_scale)
			_draw_button(label, fork_status, false, font, 15)
		if handling.guides or (cab_view and handling.preset != "simulation"):
			for point: Vector2 in fork_cues:
				if not label.has_point(point) and _fork_cue_visible(point):
					if handling.guides:
						draw_circle(point, 8, PUCK_INK, false, 4.0, true)
						draw_circle(point, 8, ENAMEL, false, 2.0, true)
					draw_line(point - Vector2(5, 5), point + Vector2(5, -5), TEXT_COLOUR, 2.0)
	if _regions.has(highlight) and _region_enabled(highlight):
		_draw_highlight(_regions[highlight])


## A pulsing enamel ring around a control, drawn over its plate.
func _draw_highlight(rect: Rect2) -> void:
	var unit := _control_scale
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.0055)
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.set_corner_radius_all(roundi(11 * unit))
	ring.anti_aliasing = true
	ring.border_color = Color(ENAMEL, lerpf(0.75, 1.0, pulse))
	ring.set_border_width_all(maxi(2, roundi(3 * unit)))
	draw_style_box(ring, rect.grow((3.0 + 2.0 * pulse) * unit))
	var halo := StyleBoxFlat.new()
	halo.draw_center = false
	halo.set_corner_radius_all(roundi(15 * unit))
	halo.anti_aliasing = true
	halo.border_color = Color(ENAMEL, 0.45 * (1.0 - pulse))
	halo.set_border_width_all(maxi(1, roundi(2 * unit)))
	draw_style_box(halo, rect.grow((8.0 + 7.0 * pulse) * unit))


func _fork_cue_visible(point: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return false
	for region: String in _regions:
		if _region_enabled(region) and _regions[region].grow(5.0).has_point(point):
			return false
	return true


func _draw_view_buttons() -> void:
	var unit := _control_scale
	var first: Rect2 = _regions.back
	draw_style_box(_plates[UTILITY_COLOUR], first.merge(_regions.snap))
	for region: String in VIEW_BUTTONS:
		var box: Rect2 = _regions[region]
		var centre := box.get_center()
		var active := (region == "back" and looking_back) or (region == "front" and not looking_back) or (region == "snap" and snap_back)
		var ink := ENAMEL if active else TEXT_COLOUR
		if active:
			draw_style_box(_plates[ACTIVE_COLOUR], box.grow(-2.0 * unit))
		if region != "back":
			var edge := box.position.x
			draw_line(Vector2(edge, box.position.y + 10.0 * unit),
				Vector2(edge, box.end.y - 10.0 * unit), STICK_RAIL, unit, true)
		if region == "camera":
			var body := Rect2(centre + Vector2(-12, -7) * unit, Vector2(16, 14) * unit)
			draw_rect(body, ink, false, 2 * unit)
			_draw_icon_line(centre, [Vector2(4, -3), Vector2(12, -7), Vector2(12, 7), Vector2(4, 3)], ink)
		elif region == "snap":
			draw_arc(centre, 9 * unit, -PI * 0.75, PI * 0.9, 24, ink, 2 * unit, true)
			_draw_icon_line(centre, [Vector2(-7, -13), Vector2(-7, -6), Vector2(0, -6)], ink)
			_draw_icon_line(centre, [Vector2(0, -3), Vector2(0, 0), Vector2(3, 2)], ink)
		else:
			var direction := 1.0 if region == "back" else -1.0
			_draw_arrow(centre, direction, ink)


func _draw_brake(font: Font) -> void:
	var box: Rect2 = _regions.brake
	var background := ENAMEL if parking_brake else (BRAKE_COLOUR if _service_brake else UTILITY_COLOUR)
	var ink := PUCK_INK if parking_brake or _service_brake else TEXT_COLOUR
	var unit := _control_scale
	draw_style_box(_plates[background], box)
	var caption := Rect2(box.position, Vector2(box.size.x - 58.0 * unit, box.size.y))
	_draw_caption(caption, "Parked" if parking_brake else "Brake", font, 15, ink)
	var icon := Vector2(box.end.x - 24.0 * unit, box.get_center().y)
	draw_arc(icon, 10 * unit, 0, TAU, 32, ink, 1.8 * unit, true)
	_draw_caption(Rect2(icon, Vector2.ZERO), "P", font, 13, ink)
	if not parking_brake:
		_draw_icon_line(icon - Vector2(24.0 * unit, 0.0),
			[Vector2(-2, -4), Vector2(2, 0), Vector2(-2, 4)], ink)


func _draw_icon_line(centre: Vector2, points: Array[Vector2], colour: Color) -> void:
	var path := PackedVector2Array()
	for point: Vector2 in points:
		path.append(centre + point * _control_scale)
	draw_polyline(path, colour, 2 * _control_scale, true)


func _draw_arrow(centre: Vector2, direction: float, colour: Color, icon_scale := 1.0) -> void:
	var tip := Vector2(0, 7 * direction) * icon_scale
	_draw_icon_line(centre, [Vector2(-7, -direction) * icon_scale, tip, Vector2(7, -direction) * icon_scale], colour)
	_draw_icon_line(centre, [Vector2(0, -9 * direction) * icon_scale, tip], colour)


func _draw_stick(rect: Rect2, puck: Vector2, axes: Vector2, travel: float, colour: Color,
		upper: String, lower: String, font: Font) -> void:
	draw_style_box(_plates[BUTTON_COLOUR], rect)
	var centre := rect.get_center()
	var label_size := rect.size * 0.15
	var puck_radius := minf(rect.size.x, rect.size.y) * 0.16
	var rail := (rect.size * travel).min(rect.size * 0.5 - label_size - Vector2.ONE * puck_radius)
	if axes.x > 0.0:
		_draw_rail(centre, Vector2.RIGHT * rail.x, puck.x)
		_draw_caption(Rect2(Vector2(rect.position.x, centre.y - label_size.y * 0.5), label_size), "‹", font, 18)
		_draw_caption(Rect2(Vector2(rect.end.x - label_size.x, centre.y - label_size.y * 0.5), label_size), "›", font, 18)
	if axes.y > 0.0:
		_draw_rail(centre, Vector2.DOWN * rail.y, puck.y)
		var caption := Vector2(rect.size.x, label_size.y)
		_draw_caption(Rect2(rect.position, caption), upper, font, 12)
		_draw_caption(Rect2(Vector2(rect.position.x, rect.end.y - caption.y), caption), lower, font, 12)
	_draw_puck(centre + rail * puck, puck_radius, TEXT_COLOUR if puck == Vector2.ZERO else colour)


func _draw_rail(centre: Vector2, axis: Vector2, value: float) -> void:
	draw_line(centre - axis, centre + axis, STICK_RAIL, 3.0, true)
	draw_line(centre, centre + axis * value, TEXT_COLOUR, 3.0, true)
	for mark: float in [-1.0, -0.5, 0.5, 1.0]:
		var at := centre + axis * mark
		var tick := axis.orthogonal().normalized() * (5.0 if absf(mark) == 1.0 else 3.0)
		draw_line(at - tick, at + tick, STICK_RAIL, 1.7, true)


func _draw_puck(at: Vector2, radius: float, colour: Color) -> void:
	draw_circle(at, radius, colour, true, -1.0, true)
	draw_circle(at, radius * 0.67, PUCK_INK, false, 1.6, true)
	draw_circle(at, radius * 0.23, PUCK_INK, true, -1.0, true)


func _draw_switch(rect: Rect2, title: String, axis: float, font: Font) -> void:
	draw_style_box(_plates[BUTTON_COLOUR], rect)
	var slot := Rect2(rect.position + rect.size * Vector2(0.33, 0.26), rect.size * Vector2(0.34, 0.48))
	draw_style_box(_plates[SWITCH_SLOT], slot)
	var centre := slot.get_center()
	var tick := Vector2.RIGHT * rect.size.x * 0.21
	draw_line(centre - tick, centre + tick, STICK_RAIL, 1.5, true)
	var grip_size := rect.size * Vector2(0.58, 0.11)
	var grip_centre := centre - Vector2.DOWN * rect.size.y * 0.20 * axis
	var grip := Rect2(grip_centre - grip_size * 0.5, grip_size)
	draw_style_box(_plates[TEXT_COLOUR if axis == 0.0 else ENAMEL], grip)
	var ridge := Vector2.RIGHT * grip_size.x * 0.24
	draw_line(grip_centre - ridge, grip_centre + ridge, PUCK_INK, 1.7, true)
	var caption := Vector2(rect.size.x, rect.size.y * 0.14)
	_draw_caption(Rect2(rect.position, caption), title, font, 14)
	var arrow_centre := rect.position + caption * 0.5
	_draw_arrow(arrow_centre + Vector2.DOWN * rect.size.y * 0.11, -1.0,
		ENAMEL if axis > 0.0 else TEXT_COLOUR, 0.64)
	_draw_arrow(arrow_centre + Vector2.DOWN * rect.size.y * 0.75, 1.0,
		ENAMEL if axis < 0.0 else TEXT_COLOUR, 0.64)


func _draw_button(rect: Rect2, title: String, active: bool, font: Font, font_size: int = 18,
	background: Color = BUTTON_COLOUR) -> void:
	draw_style_box(_plates[ACTIVE_COLOUR if active else background], rect.grow(-1.0))
	_draw_caption(rect, title, font, font_size, PUCK_INK if background == ENAMEL else TEXT_COLOUR)


func _draw_caption(rect: Rect2, title: String, font: Font, font_size: int, colour := TEXT_COLOUR) -> void:
	var scaled_size := maxi(10, roundi(font_size * _control_scale))
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, scaled_size).x
	var baseline := (font.get_ascent(scaled_size) - font.get_descent(scaled_size)) * 0.5
	draw_string(font, rect.get_center() + Vector2(-width * 0.5, baseline), title, HORIZONTAL_ALIGNMENT_LEFT, -1, scaled_size, colour)
