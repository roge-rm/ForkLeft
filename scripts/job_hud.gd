extends MarginContainer

signal job_selected(index: int)
signal action_pressed
signal truck_pressed
signal sound_pressed
signal pause_pressed
signal android_back

const ScreenInsets := preload("res://scripts/screen_insets.gd")
const FIRST_LESSON := 3
enum Status { IDLE, ACTIVE, PAUSE }

var _floor: Button
var _raised: Button
var _yard: Button
var _practice: Button
var _lessons: HBoxContainer
var _lesson_buttons: Array[Button]
var _truck: Button
var _sound: Button
var _pause: Button
var _action: Button
var _objective: Label
var _clock: Label
var _dispatch: HBoxContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	resized.connect(_update_margins)
	_update_margins()
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.07, 0.13, 0.16, 0.90)
	background.content_margin_left = 9
	background.content_margin_right = 9
	background.content_margin_top = 6
	background.content_margin_bottom = 7
	panel.add_theme_stylebox_override("panel", background)
	add_child(panel)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)
	_objective = Label.new()
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(_objective)
	_clock = Label.new()
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_clock)

	_dispatch = _row(column)
	var group := ButtonGroup.new()
	_floor = _button(_dispatch, "Floor")
	_floor.toggle_mode = true
	_floor.button_group = group
	_floor.pressed.connect(func() -> void: job_selected.emit(0))
	_raised = _button(_dispatch, "Raised")
	_raised.toggle_mode = true
	_raised.button_group = group
	_raised.pressed.connect(func() -> void: job_selected.emit(1))
	_yard = _button(_dispatch, "Yard")
	_yard.toggle_mode = true
	_yard.button_group = group
	_yard.pressed.connect(func() -> void: job_selected.emit(2))
	_practice = _button(_dispatch, "Practice")
	_practice.toggle_mode = true
	_practice.button_group = group
	_practice.pressed.connect(func() -> void: job_selected.emit(FIRST_LESSON))
	_lessons = _row(column)
	var lesson_group := ButtonGroup.new()
	for label: String in ["Reverse", "Floor lift", "Shelf lift"]:
		var index := FIRST_LESSON + _lesson_buttons.size()
		var lesson := _button(_lessons, label)
		lesson.toggle_mode = true
		lesson.button_group = lesson_group
		lesson.pressed.connect(func() -> void: job_selected.emit(index))
		_lesson_buttons.append(lesson)
	_lessons.hide()

	var actions := _row(column)
	_truck = _button(actions, "Counterbalance")
	_truck.pressed.connect(func() -> void: truck_pressed.emit())
	_sound = _button(actions, "Sound on")
	_sound.pressed.connect(func() -> void: sound_pressed.emit())
	_pause = _button(actions, "Pause")
	_pause.pressed.connect(func() -> void: pause_pressed.emit())
	_action = _button(actions, "Start")
	_action.pressed.connect(func() -> void: action_pressed.emit())


func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		pause_pressed.emit()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		android_back.emit()
	elif what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		_update_margins()


func _update_margins() -> void:
	var margins := ScreenInsets.get_insets(get_viewport_rect().size)
	add_theme_constant_override("margin_left", 12 + ceili(margins.x))
	add_theme_constant_override("margin_right", 12 + ceili(margins.z))
	add_theme_constant_override("margin_top", 12 + ceili(margins.y))


func show_job(index: int, elapsed: float, best: float, objective: String, action: String,
		truck: Dictionary, rival_time: float, status: Status) -> void:
	var training := index >= FIRST_LESSON
	_floor.set_pressed_no_signal(index == 0)
	_raised.set_pressed_no_signal(index == 1)
	_yard.set_pressed_no_signal(index == 2)
	_practice.set_pressed_no_signal(training)
	for lesson: int in _lesson_buttons.size():
		_lesson_buttons[lesson].set_pressed_no_signal(index == FIRST_LESSON + lesson)
	_dispatch.visible = status != Status.PAUSE
	_lessons.visible = training and status == Status.IDLE
	_objective.text = "Paused" if status == Status.PAUSE else objective
	_clock.text = _format_time(elapsed)
	if not training:
		_clock.text += "    Best  " + (_format_time(best) if best > 0 else "–")
	if rival_time > 0.0:
		_clock.text += "    Rival  " + _format_time(rival_time)
	_action.text = action
	_truck.text = "%s (%d kg)" % [truck.name, truck.capacity]
	_truck.visible = status == Status.IDLE
	_sound.visible = status == Status.IDLE
	_pause.visible = status != Status.IDLE
	_pause.text = "Resume" if status == Status.PAUSE else "Pause"


func show_sound(enabled: bool) -> void:
	_sound.text = "Sound on" if enabled else "Sound off"


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	return row


func _button(parent: Control, caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 45
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	return button


func _format_time(seconds: float) -> String:
	var hundredths := floori(seconds * 100.0)
	return "%02d:%02d.%02d" % [hundredths / 6000, (hundredths / 100) % 60, hundredths % 100]
