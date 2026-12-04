extends Control

const GAME := preload("res://scenes/main.tscn")
const Dispatch := preload("res://scripts/dispatch.gd")
const Career := preload("res://scripts/career.gd")
const HUD := preload("res://scripts/job_hud.gd")
const Kit := preload("res://art/kit/service_kit.gd")
const Operator := preload("res://art/kit/operator_art.gd")
const ScreenInsets := preload("res://scripts/screen_insets.gd")
const WorkRadio := preload("res://scripts/work_radio.gd")
const AudioMix := preload("res://scripts/audio_mix.gd")
const ICON := preload("res://art/kit/launcher.svg")
const HOME_ART := preload("res://art/menu/loading-bay.jpg")
const INK := Color("172640")
const PANEL := Color("23395B")
const LINE := Color("536580")
const IVORY := Color("EFE8D6")
const ENAMEL := Color("E8B923")

enum Page { SPLASH, HOME, CAREERS, CAREER_SLOT, CAREER_NAME, CAREER_DELETE, OPERATOR, SETTINGS, GAME }

var options_path := Dispatch.OPTIONS_PATH
var career_path := Dispatch.Career.SAVE_PATH
var splash_seconds := 1.1
var _options := ConfigFile.new()
var _background: ColorRect
var _home_art: TextureRect
var _page: MarginContainer
var _screen := Page.SPLASH
var _game: Dispatch
var _radio: WorkRadio
var _preview: Operator
var _facial_row: Control
var _slot := 0
var _slot_career: Career
var _operator_draft := {}
var _menu_notice: Label


func _ready() -> void:
	_options.load(options_path)
	AudioMix.apply(_options)
	_background = ColorRect.new()
	_background.color = INK
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_home_art = TextureRect.new()
	_home_art.texture = HOME_ART
	_home_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_home_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_home_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.add_child(_home_art)
	_home_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_update_margins)
	var page := _new_page(Page.SPLASH)
	var brand := _column(page, 8)
	_brand(brand, 186)
	var version := _label(brand, str(ProjectSettings.get_setting("application/config/version")), 19)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	get_tree().create_timer(splash_seconds).timeout.connect(_finish_splash)
	if OS.has_feature("web"):
		RenderingServer.frame_post_draw.connect(func() -> void:
			JavaScriptBridge.eval("window.forkleftShown?.()"), CONNECT_ONE_SHOT)


func _input(event: InputEvent) -> void:
	if _screen != Page.SPLASH:
		return
	if (event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey) and event.is_pressed():
		_finish_splash()
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if _screen != Page.GAME and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		_back()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _screen != Page.GAME:
		_back()
	elif what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		_update_margins()
	elif what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST] and _screen == Page.SETTINGS:
		_save_options()


func _back() -> void:
	match _screen:
		Page.SPLASH:
			_finish_splash()
		Page.SETTINGS, Page.CAREERS:
			_show_home()
		Page.CAREER_SLOT:
			_show_careers()
		Page.CAREER_NAME:
			_cancel_name()
		Page.CAREER_DELETE, Page.OPERATOR:
			for popup: PopupMenu in _page.find_children("*", "PopupMenu", true, false):
				if popup.visible:
					popup.hide()
					return
			_show_slot()
		Page.HOME:
			if not OS.has_feature("web"):
				get_tree().quit()


func _finish_splash() -> void:
	if _screen != Page.SPLASH:
		return
	_radio = WorkRadio.new()
	_radio.name = "WorkRadio"
	_radio.enabled = _play_option("music", true)
	add_child(_radio)
	_show_home()


func _show_home() -> void:
	if _screen == Page.SETTINGS:
		_save_options()
	_new_page(Page.HOME)
	var buttons := _column(_page, 9)
	buttons.custom_minimum_size.x = 230
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_END
	buttons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var title := _label(buttons, "ForkLeft", 53)
	title.add_theme_constant_override("outline_size", 5)
	title.add_theme_color_override("font_outline_color", INK)
	var career_button := _button(buttons, "Career", _show_careers, true)
	_button(buttons, "Practice", func() -> void: _start_mode(HUD.FIRST_LESSON))
	_button(buttons, "Time trials", func() -> void: _start_mode(0))
	_button(buttons, "Settings", _show_settings)
	career_button.grab_focus()


func _show_careers() -> void:
	_slot_career = null
	var column := _career_page(Page.CAREERS, "Career")
	for slot: int in Career.SLOT_COUNT:
		var path := Career.slot_path(career_path, slot)
		var caption := "Empty slot"
		if FileAccess.file_exists(path):
			var summary := Career.slot_summary(path)
			caption = "Unreadable save" if summary.is_empty() else "%s  ·  Day %d" % [summary.name, summary.day]
		var button := _button(column, "Slot %d   %s" % [slot + 1, caption], _select_slot.bind(slot))
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_button(column, "Back", _show_home)


func _select_slot(slot: int) -> void:
	_slot = slot
	var path := Career.slot_path(career_path, _slot)
	if FileAccess.file_exists(path):
		_slot_career = Career.new(path)
		_show_slot()
	else:
		_show_name()


func _show_slot() -> void:
	var valid := _slot_career.error == OK
	var title := _slot_career.career_name() if valid else "Slot %d" % (_slot + 1)
	var column := _career_page(Page.CAREER_SLOT, title)
	if valid:
		_label(column, "Slot %d  ·  Day %d" % [_slot + 1, _slot_career.day()], 17)
		_button(column, "Continue", _continue_career, true)
		_button(column, "Operator", _show_operator)
		_button(column, "Rename", _show_name)
	else:
		_label(column, "This career could not be opened.", 17)
	_button(column, "Delete career", _show_delete)
	_button(column, "Back", _show_careers)
	_add_menu_notice(column)


func _continue_career() -> void:
	if _slot_career.operator_profile({}).is_empty():
		var legacy := Operator.read_profile(_options)
		if _slot_career.save_identity(_slot_career.career_name(), legacy) != OK:
			_show_menu_notice("Could not save the career.")
			return
	_start_mode(HUD.PAID_SHIFT)


func _show_name() -> void:
	var creating := _slot_career == null
	var column := _career_page(Page.CAREER_NAME, "New career" if creating else "Rename career")
	var field := LineEdit.new()
	field.placeholder_text = "Career name"
	field.accessibility_name = "Career name"
	field.text = "" if creating else _slot_career.career_name()
	field.max_length = Career.NAME_LIMIT
	field.custom_minimum_size.y = 46
	field.add_theme_font_size_override("font_size", 19)
	column.add_child(field)
	var save_name := _button(column, "Create career" if creating else "Save name", _save_name.bind(field), true)
	save_name.disabled = field.text.strip_edges().is_empty()
	field.text_changed.connect(func(value: String) -> void: save_name.disabled = value.strip_edges().is_empty())
	field.text_submitted.connect(func(_value: String) -> void: _save_name(field))
	_button(column, "Back", _cancel_name)
	_add_menu_notice(column)
	field.grab_focus()


func _cancel_name() -> void:
	if _slot_career == null:
		_show_careers()
	else:
		_show_slot()


func _save_name(field: LineEdit) -> void:
	var name := field.text.strip_edges()
	if name.is_empty():
		return
	if _slot_career == null:
		var path := Career.slot_path(career_path, _slot)
		if FileAccess.file_exists(path):
			_show_menu_notice("This slot is already in use.")
			return
		var created := Career.new(path, name, Operator.normalise_profile({}))
		if created.error != OK:
			_show_menu_notice("Could not create the career.")
			return
		_slot_career = created
	elif _slot_career.save_identity(name, _slot_career.operator_profile(Operator.read_profile(_options))) != OK:
		_show_menu_notice("Could not save the name.")
		return
	field.release_focus()
	_show_slot()


func _show_delete() -> void:
	var column := _career_page(Page.CAREER_DELETE, "Delete career?")
	var name := _slot_career.career_name() if _slot_career.error == OK else "Slot %d" % (_slot + 1)
	_label(column, "%s and its progress will be erased." % name, 17).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button(column, "Delete permanently", _delete_career)
	_button(column, "Cancel", _show_slot, true).grab_focus()
	_add_menu_notice(column)


func _delete_career() -> void:
	var path := Career.slot_path(career_path, _slot)
	var result := DirAccess.remove_absolute(path)
	if result == OK or result == ERR_FILE_NOT_FOUND:
		_show_careers()
	else:
		_show_menu_notice("Could not delete the career.")


func _career_page(screen: Page, title: String) -> VBoxContainer:
	var column := _column(_new_page(screen), 8)
	column.custom_minimum_size.x = 390
	var heading := _label(column, title, 30)
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return column


func _add_menu_notice(parent: Control) -> void:
	_menu_notice = _label(parent, "", 16)
	_menu_notice.add_theme_color_override("font_color", ENAMEL)
	_menu_notice.hide()


func _show_menu_notice(message: String) -> void:
	_menu_notice.text = message
	_menu_notice.show()


func _show_settings() -> void:
	var page := _new_page(Page.SETTINGS)
	var column := _column(page, 10)
	column.custom_minimum_size.x = 344.0
	_label(column, "Settings", 30)
	_volume_slider(column, "Music", "music")
	_volume_slider(column, "Effects", "sound")
	_select(column, "Camera", ["Chase", "Cab"], int(_play_option("cab", false)),
		func(index: int) -> void: _set_play_option("cab", index == 1))
	_select(column, "Hints", ["On", "Off"], int(not _play_option("hints", true)),
		func(index: int) -> void: _set_play_option("hints", index == 0))
	_button(column, "Back", _show_home)


func _show_operator() -> void:
	var page := _new_page(Page.OPERATOR)
	var row := _row(page, 18)
	_build_preview(row)
	var column := _column(row, 7)
	_label(column, "Operator", 30)
	_operator_draft = Operator.normalise_profile(_slot_career.operator_profile(Operator.read_profile(_options)))
	var profile := _operator_draft
	_preview.dress(profile)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	var safe := ScreenInsets.get_insets(get_viewport_rect().size)
	# Page height less the margins, the title and Back.
	scroll.custom_minimum_size = Vector2(490, maxf(get_viewport_rect().size.y - safe.y - safe.w - 32.0 - 109.0, 180.0))
	column.add_child(scroll)
	var lists := _row(scroll, 12)
	var choices := _column(lists, 7)
	choices.custom_minimum_size.x = 244.0
	for field: String in Operator.CHOICES:
		var title: String = {"body": "Body", "skin": "Skin tone", "style": "Hair style", "hair": "Hair colour",
			"facial": "Facial hair", "headwear": "Headwear", "glasses": "Glasses", "workwear": "Workwear",
			"vest": "Hi-vis vest"}[field]
		var choice := _select(choices, title, Operator.CHOICES[field], profile[field], _dress_operator.bind(field))
		# One width for every list so they line up.
		choice.get_child(1).custom_minimum_size.x = 140
		if field == "facial":
			_facial_row = choice
	var features := _column(lists, 7)
	features.custom_minimum_size.x = 220.0
	for field: String in Operator.FEATURES:
		var title: String = {"build": "Build", "face": "Face width", "jaw": "Jaw width", "cheeks": "Cheeks",
			"nose": "Nose size", "eyes": "Eye size", "brow": "Brow height", "lips": "Lips"}[field]
		_feature_slider(features, title, field, profile[field])
	_facial_row.visible = profile.body == 0
	var actions := _row(column, 10)
	_button(actions, "Save operator", _save_operator, true)
	_button(actions, "Cancel", _show_slot)
	_add_menu_notice(column)


func _save_operator() -> void:
	if _slot_career.save_identity(_slot_career.career_name(), _operator_draft) == OK:
		_show_slot()
	else:
		_show_menu_notice("Could not save the operator.")


func _dress_operator(index: int, field: String) -> void:
	_operator_draft[field] = index
	_preview.dress(_operator_draft)
	_facial_row.visible = _operator_draft.body == 0


func _feature_slider(parent: Control, title: String, field: String, value: float) -> void:
	var row := _row(parent, 12)
	var label := _label(row, title, 17)
	label.custom_minimum_size.x = 100
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(0, 46)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.min_value = -1.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.tick_count = 3
	slider.value = value
	slider.value_changed.connect(func(weight: float) -> void:
		_operator_draft[field] = weight
		_preview.dress(_operator_draft))
	row.add_child(slider)


func _build_preview(parent: Control) -> void:
	var panel := SubViewportContainer.new()
	panel.name = "OperatorPreview"
	panel.custom_minimum_size = Vector2(210, 344)
	panel.stretch = true
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	var preview := SubViewport.new()
	preview.own_world_3d = true
	preview.handle_input_locally = false
	panel.add_child(preview)
	var environment := WorldEnvironment.new()
	var studio := Environment.new()
	studio.background_mode = Environment.BG_COLOR
	studio.background_color = Color("847F76")
	studio.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	studio.ambient_light_color = Color("F1EBE1")
	studio.ambient_light_energy = 0.72
	environment.environment = studio
	preview.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-38, -36, 0)
	light.light_energy = 0.65
	preview.add_child(light)
	var seat := Kit.Builder.new()
	seat.box(Vector3(0, 0.13, 0.30), Vector3(0.12, 0.29, 0.25), Kit.MAST, 0.014)
	seat.box(Vector3(0, 0.38, 0.25), Vector3(0.48, 0.12, 0.45), Kit.SEAT, 0.022)
	seat.box(Vector3(0, 0.62, 0.48), Vector3(0.47, 0.39, 0.12), Kit.SEAT, 0.022)
	seat.box(Vector3(0, 0.255, -0.25), Vector3(0.60, 0.06, 0.69), Kit.MAST, 0.012)
	seat.box(Vector3(0, 0.11, -0.25), Vector3(0.35, 0.23, 0.43), Kit.MAST, 0.020)
	seat.box(Vector3(0, -0.05, 0.05), Vector3(2, 0.10, 2), Kit.CONCRETE)
	# Wheel and levers where the LPG Counterbalance has them, for the operator's hands.
	var column := Basis(Vector3.RIGHT, 0.86)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.133
	rim.outer_radius = 0.167
	rim.rings = 24
	rim.ring_segments = 8
	seat.add(rim, Transform3D(column, Vector3(0, 0.625, -0.405)), Kit.SEAT)
	seat.cylinder(Vector3(0, 0.625, -0.405) - column.y * 0.12, 0.032, 0.22, Kit.MAST, 0.0, column)
	seat.box(Vector3(0, 0.43, -0.60), Vector3(0.34, 0.30, 0.18), Kit.MAST, 0.02)
	seat.box(Vector3(0.22, 0.50, -0.55), Vector3(0.14, 0.12, 0.14), Kit.MAST, 0.014)
	for lever: int in 2:
		var x := 0.19 + lever * 0.055
		seat.cylinder(Vector3(x, 0.605, -0.50), 0.009, 0.12, Kit.STEEL, 0.0, column)
		seat.box(Vector3(x, 0.645, -0.455), Vector3(0.03, 0.045, 0.038), Kit.TIP if lever == 0 else Kit.SEAT,
			0.008, column)
	var stand := Node3D.new()
	preview.add_child(stand)
	seat.build(stand, "Seat")
	_preview = Operator.new()
	preview.add_child(_preview)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.54
	preview.add_child(camera)
	camera.look_at_from_position(Vector3(1.35, 1.20, -2.58), Vector3(0, 0.62, 0.05))
	camera.make_current()


func _start_mode(job: int) -> void:
	if _game != null:
		return
	_screen = Page.GAME
	_page.hide()
	_page.queue_free()
	_page = null
	_preview = null
	_background.hide()
	_game = GAME.instantiate()
	_game.options_path = options_path
	if job == HUD.PAID_SHIFT:
		_game.career_path = Career.slot_path(career_path, _slot)
	_slot_career = null
	_game.entry_job = job
	_game.from_main_menu = true
	_game.shared_radio = _radio
	_game.main_menu_requested.connect(_leave_mode, CONNECT_DEFERRED)
	add_child(_game)


func _leave_mode() -> void:
	if _game == null:
		return
	remove_child(_game)
	_game.queue_free()
	_game = null
	_options.load(options_path)
	_show_home()


func _play_option(field: String, fallback: bool) -> bool:
	return bool(_options.get_value("play", field, fallback))


func _set_play_option(field: String, value: bool) -> void:
	_options.set_value("play", field, value)
	_save_options()


func _save_options() -> void:
	if _options.save(options_path) != OK:
		push_warning("Could not save ForkLeft options.")


func _new_page(screen: Page) -> Control:
	_screen = screen
	_background.show()
	_home_art.visible = screen == Page.HOME
	if _page != null:
		_page.hide()
		_page.queue_free()
	_preview = null
	_page = MarginContainer.new()
	add_child(_page)
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_update_margins()
	if screen == Page.HOME:
		return _page
	var centre := CenterContainer.new()
	_page.add_child(centre)
	return centre


func _update_margins() -> void:
	if _page == null:
		return
	var safe := ScreenInsets.get_insets(get_viewport_rect().size)
	var home_gutter := roundi(get_viewport_rect().size.x * 0.045) if _screen == Page.HOME else 0
	_page.add_theme_constant_override("margin_left", 20 + ceili(safe.x))
	_page.add_theme_constant_override("margin_top", 16 + ceili(safe.y))
	_page.add_theme_constant_override("margin_right", 20 + home_gutter + ceili(safe.z))
	_page.add_theme_constant_override("margin_bottom", 16 + ceili(safe.w))


func _brand(parent: Control, width: float) -> void:
	var icon := TextureRect.new()
	icon.texture = ICON
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(width, width)
	parent.add_child(icon)
	var nameplate := _label(parent, "ForkLeft", 42)
	nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _column(parent: Control, gap: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", gap)
	parent.add_child(column)
	return column


func _row(parent: Control, gap: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	parent.add_child(row)
	return row


func _label(parent: Control, title: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", IVORY)
	parent.add_child(label)
	return label


func _button(parent: Control, title: String, action: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = title
	_style_button(button, primary)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _volume_slider(parent: Control, title: String, field: String) -> void:
	var row := _row(parent, 14)
	var level := AudioMix.volume(_options, field) if _play_option(field, true) else 0
	var caption := _label(row, "%s · %d%%" % [title, level], 17)
	caption.custom_minimum_size.x = 129
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(0, 46)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.max_value = 100
	slider.step = 5
	slider.tick_count = 5
	slider.value = level
	slider.value_changed.connect(func(value: float) -> void:
		caption.text = "%s · %d%%" % [title, int(value)]
		_options.set_value("play", field, value > 0.0)
		if value > 0.0:
			_options.set_value("play", field + "_volume", int(value))
		AudioMix.apply(_options)
		if field == "music":
			_radio.enabled = value > 0.0)
	row.add_child(slider)


func _select(parent: Control, title: String, items: Array, selected: int, action: Callable) -> HBoxContainer:
	var row := _row(parent, 12)
	var label := _label(row, title, 17)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var options := OptionButton.new()
	options.custom_minimum_size.x = 133
	_style_button(options)
	for item: String in items:
		options.add_item(item)
	options.select(selected)
	options.get_popup().add_theme_constant_override("v_separation", 12)
	options.item_selected.connect(action)
	row.add_child(options)
	return row


func _style_button(button: Button, primary := false) -> void:
	button.custom_minimum_size.y = 46
	button.add_theme_font_size_override("font_size", 17)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var plate := StyleBoxFlat.new()
		plate.set_corner_radius_all(7)
		plate.set_border_width_all(1 if state == "normal" else 2)
		plate.border_color = LINE if state == "normal" else IVORY
		plate.bg_color = ENAMEL if primary else PANEL
		if state == "pressed":
			plate.bg_color = plate.bg_color.darkened(0.14)
		plate.draw_center = state != "focus"
		plate.content_margin_left = 12.0
		plate.content_margin_right = 12.0
		button.add_theme_stylebox_override(state, plate)
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(colour, INK if primary else IVORY)
