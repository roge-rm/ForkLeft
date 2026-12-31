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

const Crew := preload("res://scripts/crew_radio.gd")
const Region := preload("res://scripts/region.gd")
const Campaign := preload("res://scripts/campaign.gd")
const Handling := preload("res://scripts/handling.gd")
const Economy := preload("res://scripts/career_economy.gd")
const Truck := preload("res://scripts/truck.gd")
const Depot := preload("res://scripts/depot_view.gd")
const Map := preload("res://scripts/contract_map.gd")
const Paint := preload("res://art/kit/truck_paint.gd")

enum Page { DEPOT, WORK, SHOWROOM, BOOK, RECEIPT, YARD, CREDITS, SPLASH, HOME, CAREERS, CAREER_SLOT, CAREER_NAME, CAREER_DELETE, OPERATOR, SETTINGS, GAME }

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
var _yard_from_depot := false
var _return_depot := false
var _last_profile := Truck.STARTER
var _work_scroll := 0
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
	var build_name := "1.0-preview" if OS.has_feature("campaign_preview") else str(ProjectSettings.get_setting("application/config/version"))
	var version := _label(brand, build_name, 19)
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
		Page.DEPOT:
			_show_home()
		Page.WORK, Page.SHOWROOM, Page.BOOK:
			_depot()
		Page.RECEIPT:
			_clear_receipt()
		Page.YARD:
			_close_yard()
		Page.CREDITS:
			_depot()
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
	var buttons := _column(_page, 5)
	buttons.custom_minimum_size.x = 230
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_END
	buttons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var title := _label(buttons, "ForkLeft", 45)
	title.add_theme_constant_override("outline_size", 5)
	title.add_theme_color_override("font_outline_color", INK)
	var last := _last_slot()
	if last >= 0:
		var existing := Career.new(Career.slot_path(career_path, last))
		if existing.error == OK:
			_home_art.hide()
			var company := _column(_page, 9)
			company.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			company.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			company.custom_minimum_size.x = clampf(get_viewport_rect().size.x - 370, 268, 670)
			var label := _label(company, existing.career_name(), 24)
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			var yard := Depot.new()
			yard.rotate_preview = not _play_option("Reduced motion", false)
			yard.custom_minimum_size.y = 260
			company.add_child(yard)
			yard.setup(existing)
			yard.picked.connect(func(_what: String) -> void: _quick_start())
			var active: Dictionary = existing.company().active
			_caption(company, active.get("name", Truck.PROFILES[existing.truck()].name) + "   ·   " + Economy.money(existing.cash()))
	var primary := "Take your first shift"
	if last >= 0:
		var summary := Career.slot_summary(Career.slot_path(career_path, last))
		primary = "Continue · Day %d" % summary.day
	var career_button := _button(buttons, primary, _quick_start, true)
	_button(buttons, "Career", _show_careers)
	var extras := _row(buttons, 6)
	_button(extras, "Free play", _yard.bind(false))
	_button(extras, "Challenges", _challenges)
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
		if _slot_career.company().active.is_empty() and _slot_career.company().receipt.is_empty():
			_button(column, "Daily work", _daily_only)
		_button(column, "Operator", _show_operator)
		_button(column, "Rename", _show_name)
	else:
		_label(column, "This career could not be opened.", 17)
	_button(column, "Delete career", _show_delete)
	_button(column, "Back", _show_careers)
	_add_menu_notice(column)


func _daily_only() -> void:
	if _slot_career.operator_profile({}).is_empty():
		if _slot_career.save_identity(_slot_career.career_name(), Operator.read_profile(_options)) != OK:
			_show_menu_notice("Could not save the career.")
			return
	_start_mode(HUD.PAID_SHIFT)


func _continue_career() -> void:
	if _slot_career.operator_profile({}).is_empty():
		var legacy := Operator.read_profile(_options)
		if _slot_career.save_identity(_slot_career.career_name(), legacy) != OK:
			_show_menu_notice("Could not save the career.")
			return
	_options.set_value("play", "slot", _slot)
	_save_options()
	_resume_company()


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
	var body := _column(page, 8)
	_label(body, "Settings", 30)
	var column := _scroll_column(body, 384, 278)
	_volume_slider(column, "Music", "music")
	_volume_slider(column, "Effects", "sound")
	_select(column, "Camera", ["Chase", "Cab"], int(_play_option("cab", false)),
		func(index: int) -> void: _set_play_option("cab", index == 1))
	var helpers := CheckButton.new()
	helpers.name = "DeliveryHelpers"
	helpers.text = "Keep delivery helpers on"
	_style_button(helpers)
	helpers.button_pressed = _play_option("delivery_helpers", false)
	helpers.toggled.connect(func(enabled: bool) -> void: _set_play_option("delivery_helpers", enabled))
	column.add_child(helpers)
	_select(column, "Hints", ["On", "Off"], int(not _play_option("hints", true)),
		func(index: int) -> void: _set_play_option("hints", index == 0))
	Handling.add_settings(column, _options, _save_options)
	for option: String in ["Reduced motion", "High contrast", "Larger type"]:
		_select(column, option, ["Off", "On"], int(_play_option(option, false)),
			func(index: int) -> void: _set_play_option(option, index == 1))
	_button(body, "Back", _show_home)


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


func _start_mode(job: int, order := {}) -> void:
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
	if not order.is_empty():
		_game.career_path = ""
		_game.order = order
		if order.get("mission") == 1 and not _options.has_section_key("handling", "elevated"):
			_game.order.handling = order.get("handling", {}).duplicate()
			if _game.order.handling.is_empty():
				_game.order.handling = Handling.read(_options)
			_game.order.handling.elevated = true
		if not order.get("sandbox", false) and not order.has("challenge"):
			_game.company_owner = _slot_career
		_game.story_started.connect(_attach_site)
		_game.practice_requested.connect(_practice_from_order, CONNECT_DEFERRED)
	elif job == HUD.PAID_SHIFT:
		_game.career_path = Career.slot_path(career_path, _slot)
	_slot_career = null
	_game.entry_job = job
	_game.from_main_menu = true
	_game.shared_radio = _radio
	_game.main_menu_requested.connect(_leave_mode, CONNECT_DEFERRED)
	add_child(_game)


func _practice_from_order(lesson: int) -> void:
	_leave_mode()
	_return_depot = true
	_start_mode(lesson)


func _leave_mode() -> void:
	if _game == null:
		return
	var demo: bool = _game.order.get("demo", false)
	var challenge := _game.order.has("challenge")
	var sandbox: bool = _game.order.get("sandbox", false)
	remove_child(_game)
	_game.queue_free()
	_game = null
	_options.load(options_path)
	if demo:
		_slot_career = Career.new(Career.slot_path(career_path, _slot))
		_showroom(_last_profile)
	elif challenge:
		_challenges()
	elif sandbox:
		_yard(_yard_from_depot)
	elif _return_depot:
		_return_depot = false
		_slot_career = Career.new(Career.slot_path(career_path, _slot))
		if _slot_career.error == OK:
			_depot()
		else:
			_show_slot()
	else:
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
	label.add_theme_font_size_override("font_size", font_size + (2 if _play_option("Larger type", false) else 0))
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
		plate.bg_color = ENAMEL if primary else (Color("081323") if _play_option("High contrast", false) else PANEL)
		if state == "pressed":
			plate.bg_color = plate.bg_color.darkened(0.14)
		plate.draw_center = state != "focus"
		plate.content_margin_left = 12.0
		plate.content_margin_right = 12.0
		button.add_theme_stylebox_override(state, plate)
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(colour, INK if primary else IVORY)


func _last_slot() -> int:
	var preferred := clampi(int(_options.get_value("play", "slot", 0)), 0, Career.SLOT_COUNT - 1)
	for offset: int in Career.SLOT_COUNT:
		var slot := (preferred + offset) % Career.SLOT_COUNT
		if not Career.slot_summary(Career.slot_path(career_path, slot)).is_empty():
			return slot
	return -1


func _quick_start() -> void:
	_slot = _last_slot()
	if _slot < 0:
		for slot: int in Career.SLOT_COUNT:
			if not FileAccess.file_exists(Career.slot_path(career_path, slot)):
				_slot = slot
				break
	if _slot < 0:
		_show_careers()
		return
	_slot_career = Career.new(Career.slot_path(career_path, _slot), "ForkLeft %d" % (_slot + 1),
		Operator.normalise_profile({}))
	if _slot_career.error != OK:
		_show_slot()
		return
	_continue_career()


func _resume_company() -> void:
	if not _slot_career.can_change_truck():
		_regular_work()
	elif _slot_career.orientation_pending():
		_book(1)
	else:
		_depot()


func _regular_work() -> void:
	_return_depot = true
	_start_mode(HUD.PAID_SHIFT)


func _launch_story() -> void:
	_return_depot = true
	_start_mode(HUD.PAID_SHIFT, _slot_career.company().active)


func _book(id: int) -> void:
	if _slot_career.book_story(id, Handling.read(_options)) == OK:
		_launch_story()
	else:
		_depot("Could not save this job.")


func _attach_site() -> void:
	var job := _game.order
	if job.get("demo", false):
		return
	if job.get("sandbox", false):
		load("res://scripts/play_yard.gd").attach(_game, job)
		return
	var site: Node = load("res://scripts/story_site.gd").new()
	_game.shift.add_child(site)
	_game.worksite = site
	site.setup(_game, job)
	if job.has("challenge"):
		_game.shift.hint(job.brief)
		load("res://scripts/challenges.gd").attach(_game, job)
	else:
		var callout := Crew.new()
		_game.hud.add_child(callout)
		callout.setup(_game, job)


func _scroll_column(parent: Control, width: float, height: float) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.custom_minimum_size = Vector2(width, height)
	parent.add_child(scroll)
	var column := _column(scroll, 7)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return column


func _caption(parent: Control, title: String, size_px := 17) -> Label:
	var label := _label(parent, title, size_px)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _sheet(page: Page, title: String, back: Callable) -> VBoxContainer:
	var main := _column(_new_page(page), 9)
	var safe := ScreenInsets.get_insets(get_viewport_rect().size)
	main.custom_minimum_size.x = minf(960, get_viewport_rect().size.x - 46 - safe.x - safe.z)
	var top := _row(main, 12)
	_button(top, "Back", back)
	var heading := _label(top, title, 23)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var balance := _label(top, Economy.money(_slot_career.cash()), 19)
	balance.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	balance.add_theme_color_override("font_color", ENAMEL)
	return main


func _view(parent: Control, profile := -1) -> Depot:
	var scene := Depot.new()
	scene.custom_minimum_size = Vector2(264, 242)
	scene.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scene.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scene.rotate_preview = not _play_option("Reduced motion", false)
	parent.add_child(scene)
	scene.setup(_slot_career, profile)
	return scene


func _depot(notice := "") -> void:
	var data := _slot_career.company()
	if not data.receipt.is_empty():
		_receipt(notice)
		return
	var main := _sheet(Page.DEPOT, "%s   ·   Day %d" % [_slot_career.career_name(), _slot_career.day()], _show_home)
	var body := _row(main, 14)
	var scene := _view(body)
	scene.picked.connect(_pick_depot)
	var menu := _scroll_column(body, 265, 296)
	_label(menu, Campaign.CHAPTERS[Campaign.stage(data.done, data.entry) - 1], 18)
	if not notice.is_empty():
		_caption(menu, notice)
	if not data.active.is_empty():
		_caption(menu, data.active.name)
		if data.active.has("checkpoint"):
			_caption(menu, "Saved after %d deliveries" % data.active.checkpoint.status.count(1), 15)
		var resume := "Resume job"
		if data.active.has("first_leg"):
			_caption(menu, Truck.PROFILES[data.active.profile].name)
			resume = "Change truck"
		_button(menu, resume, _launch_story, true)
		_button(menu, "Leave booking", func() -> void:
			if _slot_career.leave_story() == OK:
				_depot())
	else:
		_button(menu, "Dispatch", _work_orders.bind(0), true)
		var entry := _slot_career.later_start()
		if entry > 1:
			_button(menu, "Start at chapter %d" % (Campaign.chapter(entry) + 1), func() -> void:
				if _slot_career.start_at_fleet() == OK:
					_work_orders(entry))
		_button(menu, "Job board", _regular_work)
		_button(menu, "Dealer and workshop", _showroom.bind(_slot_career.truck()))
	_button(menu, "Company book", _book_page)
	_button(menu, "Free play", _yard.bind(true))
	var choices := Campaign.available(data.done, data.entry)
	var line := "All 60 jobs complete" if choices.is_empty() else "Next   ·   " + str(Campaign.JOBS[choices[0]][0])
	_caption(main, line + "     ·     %d / 60" % data.done.size())


func _pick_depot(what: String) -> void:
	if not _slot_career.company().active.is_empty():
		return
	match what:
		"truck", "workshop": _showroom(_slot_career.truck())
		"office": _work_orders(0)
		"gate": _regular_work()
		"yard": _yard(true)


func _regional_map() -> void:
	var data := _slot_career.company()
	var page := _sheet(Page.WORK, "Worksites", _depot)
	var map := Region.new()
	map.custom_minimum_size = Vector2(580, 290)
	page.add_child(map)
	map.chosen.connect(_work_orders)
	map.setup(Campaign.available(data.done, data.entry), data.done)
	_button(page, "All jobs", _work_orders.bind(0), true)


func _work_orders(id: int) -> void:
	var data := _slot_career.company()
	var choices := Campaign.available(data.done, data.entry)
	choices.append_array(data.done)
	if id == 0:
		id = choices[0]
	var job := _slot_career.story_order(id, Handling.read(_options))
	var main := _sheet(Page.WORK, Campaign.CHAPTERS[Campaign.chapter(id)], _depot)
	var body := _row(main, 14)
	var list := _scroll_column(body, 245, 283)
	var scroll := list.get_parent() as ScrollContainer
	var selected: Button
	for num: int in choices:
		var text := "%02d   %s" % [num, Campaign.JOBS[num][0]]
		if num in data.done:
			text = "✓ " + text
		var button := _button(list, text, _work_orders.bind(num))
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if id == num:
			selected = button
			button.add_theme_color_override("font_color", ENAMEL)
	scroll.set_deferred("scroll_vertical", _work_scroll)
	if selected:
		get_tree().process_frame.connect(scroll.ensure_control_visible.bind(selected), CONNECT_ONE_SHOT)
	scroll.get_v_scroll_bar().value_changed.connect(func(value: float) -> void: _work_scroll = int(value))
	var detail := _column(body, 7)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_caption(detail, "%s  ·  %s" % [job.customer, job.kind], 15)
	var summary := _row(detail, 8)
	summary.add_child(Crew.portrait(id, 44))
	var heading := _column(summary, 1)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_caption(heading, job.name, 21)
	_caption(heading, Crew.speaker(id), 14)
	var row := _row(detail, 10)
	var map := Map.new()
	map.custom_minimum_size = Vector2(150, 134)
	row.add_child(map)
	map.show_site(job)
	var facts := _scroll_column(row, 219, 154)
	facts.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_caption(facts, job.brief)
	var best: Dictionary = data.scores.get("%d/%s" % [id, "assisted" if job.handling.assisted else "manual"], {})
	if not best.is_empty():
		_caption(facts, "Best   ·   %d stars   ·   %.1f s" % [best.stars, best.time], 15)
	if job.has("skill_goal"):
		_caption(facts, "%s   +%s" % [job.skill_goal, Economy.money(job.skill_pay)], 15)
	if id in [44, 58]:
		_caption(facts, "Two trucks   ·   First leg shown", 15)
	if job.has("masses"):
		var weights := PackedStringArray()
		for weight: float in job.masses:
			weights.append("%d" % weight)
		_caption(facts, "Loads   ·   " + " / ".join(weights) + " kg", 15)
	else:
		_caption(facts, "%d %s  ·  %d kg" % [job.pickups.size(), "load" if job.pickups.size() == 1 else "loads", job.mass], 15)
	var quote: Dictionary = job.get("quote", {}).duplicate()
	if job.has("next_leg"):
		var other: Dictionary = job.next_leg
		_caption(facts, "Then %s   ·   %d %s" % [Truck.PROFILES[other.profile].name, other.pickups.size(),
			"load" if other.pickups.size() == 1 else "loads"], 15)
		for amount: String in ["net", "gross", "running", "transport"]:
			quote[amount] += other.quote[amount]
	var truck: String = Truck.PROFILES[job.profile].name
	_caption(facts, truck + ("  ·  Supplied" if not _slot_career.owns(job.profile) else ""), 15)
	if id != 1:
		_caption(facts, "Target %d:%02d  ·  %d min limit" % [int(job.target) / 60, int(job.target) % 60, job.deadline / 60], 15)
		_caption(facts, "Gross %s   Running %s   Transport %s" % [Economy.money(quote.gross),
			Economy.money(quote.running), Economy.money(quote.transport)], 15)
	var action := "Start shift   ·   %s net" % Economy.money(150 if id == 1 else quote.net)
	_button(detail, "Replay   ·   No pay" if id in data.done else action, _book.bind(id), true)
	var footer := _row(main, 10)
	_button(footer, "Worksite map", _regional_map)
	var goal := "Complete seven jobs to open the chapter’s final contract."
	if id > 55:
		goal = "Terminal contract   ·   Stage %d of 5" % (id - 55)
	elif id in data.done:
		goal = "Replay to improve your best grade."
	var message := _caption(footer, goal, 15)
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	message.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _receipt(note := "", expanded := false) -> void:
	var data := _slot_career.company()
	var bill: Dictionary = data.receipt
	var id: int = bill.mission
	var page := _sheet(Page.RECEIPT, Campaign.JOBS[id][0], _clear_receipt)
	var row := _row(page, 14)
	_view(row, bill.profile)
	var right := _scroll_column(row, 326, 300)
	_label(right, "Replay" if bill.replay else "Net pay   " + Economy.money(bill.net), 26)
	var grade := preload("res://scripts/grade_stars.gd").new(28)
	grade.stars = bill.get("stars", 0)
	right.add_child(grade)
	_caption(right, "%s   ·   %d / %d" % [bill.reason, bill.delivered, bill.total])
	var comment := _row(right, 8)
	comment.add_child(Crew.portrait(id, 48))
	_caption(comment, Crew.response(bill), 16).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if bill.has("best_move"):
		_caption(right, bill.best_move)
	if bill.has("incident"):
		_caption(right, bill.incident)
	elif bill.get("stars") == 2:
		_caption(right, "Over target by %d seconds" % ceili(bill.time - bill.target))
	if bill.has("event_label"):
		_caption(right, "%s   %s" % [bill.event_label, Economy.money(bill.get("event_pay", 0))])
		if not str(bill.get("event_note", "")).is_empty():
			_caption(right, bill.event_note, 15)
	if bill.has("crew"):
		_caption(right, "Holt Lifting   ·   " + str(bill.crew).capitalize())
	if not note.is_empty():
		_caption(right, note)
	var actions := _row(page, 10)
	if id == 1 and bill.complete and not data.get("extra_taken", false) and not bill.replay:
		_button(actions, "Take another pallet   ·   C$100", func() -> void:
			if _slot_career.take_extra(Handling.read(_options)) == OK:
				_launch_story()
			else:
				_receipt("Could not save the extra load."), true)
	if expanded and not bill.replay:
		for key: String in ["labour", "callout", "running", "transport", "bonus", "event_pay", "crew_bonus", "condition_pay", "charges", "unfinished"]:
			if bill.get(key, 0) != 0:
				_caption(right, "%s    %s" % [key.capitalize(), Economy.money(bill[key] * (-1 if key in ["running", "transport", "charges", "unfinished"] else 1))])
		if bill.has("standing_moved"):
			_caption(right, "Client standing   %d to %d" % bill.standing_moved)
	_button(actions, "Close invoice" if expanded else "Invoice", _receipt.bind("", not expanded))
	if not bill.complete:
		_button(actions, "Try again", func() -> void:
			if _slot_career.acknowledge_story() == OK:
				_book(id))
	_button(actions, "Open terminal" if id == 60 and bill.complete else "Back to depot", _clear_receipt, true)


func _clear_receipt() -> void:
	var bill: Dictionary = _slot_career.company().receipt
	if _slot_career.acknowledge_story() != OK:
		_receipt("Could not close invoice.")
	elif bill.mission == 60 and bill.complete and not bill.replay:
		_credits()
	else:
		_depot()


func _credits() -> void:
	var data := _slot_career.company()
	var page := _sheet(Page.CREDITS, "Port Mason is open", _depot)
	var counts := {}
	var favourite := Truck.STARTER
	var net := 0
	for run: Dictionary in data.history:
		counts[run.profile] = counts.get(run.profile, 0) + 1
		if counts[run.profile] > counts.get(favourite, 0):
			favourite = run.profile
		net += run.net
	var row := _row(page, 14)
	_view(row, favourite)
	var notes := _scroll_column(row, 273, 270)
	_caption(notes, _slot_career.career_name(), 24)
	_caption(notes, "Wes   ·   Save me a door on Monday.")
	_caption(notes, "Favourite   ·   " + Truck.PROFILES[favourite].name)
	_caption(notes, "%d jobs   ·   %d awards" % [data.done.size(), data.awards.size()])
	_caption(notes, "Campaign earnings   " + Economy.money(net))
	_caption(notes, "The terminal plaque is yours.")
	_caption(notes, "ForkLeft   ·   Port Mason opening crew", 16)
	for speaker: String in Crew.NAMES:
		_caption(notes, speaker, 15)
	if not _play_option("Reduced motion", false):
		var credits := page.create_tween()
		credits.tween_interval(2.5)
		credits.tween_property(notes.get_parent(), "scroll_vertical", 235, 8.0)
	_button(page, "Keep playing", _depot, true)


func _showroom(profile: int, note := "") -> void:
	_last_profile = profile
	var page := _sheet(Page.SHOWROOM, "Dealer and workshop", _depot)
	var row := _row(page, 14)
	var left := _column(row, 8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var picker := OptionButton.new()
	picker.custom_minimum_size.y = 44
	left.add_child(picker)
	for id: int in Truck.PROFILES.size():
		picker.add_item(Truck.PROFILES[id].name + ("   ✓" if _slot_career.owns(id) else ""))
	picker.select(profile)
	picker.item_selected.connect(func(id: int) -> void: _showroom(id))
	var preview := _view(left, profile)
	var panel := _scroll_column(row, 302, 301)
	var cab := CheckButton.new()
	cab.text = "Cab view"
	cab.toggled.connect(preview.set_cab)
	panel.add_child(cab)
	var labels := ["Heavy Morning", "Off Centre", "First Day", "Top Shelf", "Broken Ground",
		"Mill Parts", "Fresh Cut", "Back It In", "Just Fits", "Corner Fittings"]
	var demo: int = [16, 12, 1, 23, 26, 34, 27, 17, 35, 40][profile]
	_caption(panel, "%d kg  ·  %.2f m lift" % [Truck.rated_capacity(profile, Truck.PROFILES[profile].get("load_centre", 0.6)), Truck.PROFILES[profile].lift], 19)
	_caption(panel, "Try it on " + labels[profile], 15)
	if not note.is_empty():
		_caption(panel, note)
	_button(panel, "Test drive", func() -> void:
		var job := Campaign.mission(demo)
		job.profile = profile
		job.sandbox = true
		job.demo = true
		_yard_from_depot = true
		_start_mode(HUD.PAID_SHIFT, job), true)
	if not _slot_career.owns(profile):
		var price := Economy.price(profile)
		if profile == Truck.STARTER:
			_caption(panel, "Traded in")
		elif _slot_career.day() < Economy.dealer_day(profile):
			_caption(panel, "Available on day %d" % Economy.dealer_day(profile))
		else:
			_button(panel, "Buy   ·   " + Economy.money(price), func() -> void:
				var status := _slot_career.buy_compact(false) if profile == Truck.COMPACT else _slot_career._buy_expansion_truck(profile)
				_showroom(profile, "Purchased" if status == OK else "Could not buy truck.")).disabled = _slot_career.cash() < price
			if profile == Truck.COMPACT and _slot_career.owns(Truck.STARTER):
				var due := price - Career.MINI_TRADE
				_button(panel, "Trade Mini   ·   " + Economy.money(due), func() -> void:
					_showroom(profile, "Traded" if _slot_career.buy_compact(true) == OK else "Trade failed.")).disabled = _slot_career.cash() < due
		return
	if profile != _slot_career.truck():
		_button(panel, "Use truck", func() -> void:
			_showroom(profile, "Selected" if _slot_career.select_truck(profile) == OK else "Could not switch."))
	var cost := _slot_career.service_price(profile)
	_button(panel, "Service %d%%  ·  %s" % [_slot_career.condition(profile), Economy.money(cost)], func() -> void:
		_showroom(profile, "Serviced" if _slot_career.service(profile) == OK else "Service failed.")).disabled = cost <= 0 or cost > _slot_career.cash()
	for item: String in Economy.UPGRADES:
		var price := Economy.upgrade_price(item, profile)
		var fitted := _slot_career.has_upgrade(profile, item)
		_button(panel, item.capitalize() + ("   ✓" if fitted else "   ·   " + Economy.money(price)), func() -> void:
			_showroom(profile, "Fitted" if _slot_career.buy_upgrade(profile, item) == OK else "Could not fit part.")).disabled = fitted or price > _slot_career.cash()
	for trim: String in Career.TRIM_PRICES:
		var fitted: bool = _slot_career.truck_kit(profile).get(trim, false)
		var price: int = Career.TRIM_PRICES[trim]
		var title: String = {"stripes": "Company stripes", "beacon": "Twin beacon", "clean": "Wash"}[trim]
		if trim == "clean" and _slot_career.condition(profile) == 100:
			continue
		_button(panel, title + ("   ✓" if fitted else "   ·   " + Economy.money(price)), func() -> void:
			_showroom(profile, "Done" if _slot_career.fit_trim(profile, trim) == OK else "Check balance.")).disabled = fitted or price > _slot_career.cash()
	var paints := OptionButton.new()
	paints.custom_minimum_size.y = 44
	panel.add_child(paints)
	for paint: Array in Paint.PALETTES[profile][1]:
		paints.add_item(paint[0])
	paints.select(_slot_career.truck_kit(profile).paint)
	paints.item_selected.connect(preview.set_paint)
	_button(panel, "Paint   ·   " + Economy.money(Economy.paint_price(profile)), func() -> void:
		_showroom(profile, "Painted" if _slot_career.repaint(profile, paints.selected) == OK else "Check colour and balance."))


func _book_page() -> void:
	var data := _slot_career.company()
	var page := _sheet(Page.BOOK, "Company book", _depot)
	var row := _row(page, 16)
	var left := _scroll_column(row, 325, 300)
	_label(left, "Yard", 22)
	for item: String in Career.FITTINGS:
		var cost: int = Career.FITTINGS[item]
		var fitted: bool = item in data.fittings
		_button(left, item + ("   ✓" if fitted else "   ·   " + Economy.money(cost)), func() -> void:
			_slot_career.fit_yard(item)
			_book_page()).disabled = fitted or _slot_career.cash() < cost
	_label(left, "Qualifications", 21)
	for profile: int in data.permits:
		_caption(left, Truck.PROFILES[profile].name)
	var right := _scroll_column(row, 340, 300)
	_label(right, "Awards", 22)
	var awards := {
		"Thread the Needle": "Make a tight fit",
		"Mint Condition": "Finish ten clean shifts in a row",
		"Gravity Assisted": "Deliver a dropped load",
		"That's Coming Out of Your Pay": "C$500 in stock charges",
		"David and Goliath": "Beat Wes in the Mini",
		"Fully Equipped": "Collect all ten trucks",
	}
	for item: String in awards:
		var caption := _caption(right, "✓ " + item if item in data.awards else awards[item], 16)
		if item in data.awards:
			caption.add_theme_color_override("font_color", ENAMEL)
	_caption(right, "%d / 10 trucks collected" % data.fleet.size())
	_label(right, "Customers", 21)
	for customer: String in _slot_career.clients():
		_caption(right, "%s   ·   %d / 5" % [customer, _slot_career.standing(customer)])
	_label(right, "Work history", 21)
	data.history.reverse()
	for entry: Dictionary in data.history:
		_caption(right, "%s   ·   %s" % [Campaign.JOBS[entry.id][0], Economy.money(entry.net)])
	if 60 in data.done:
		_button(right, "Opening day", _credits)


func _yard(from_depot: bool) -> void:
	_yard_from_depot = from_depot
	var parent := _new_page(Page.YARD)
	var menu: Control = load("res://scripts/play_yard.gd").new()
	menu.custom_minimum_size = get_viewport_rect().size - Vector2(40, 32)
	parent.add_child(menu)
	menu.setup(func(job: Dictionary) -> void: _start_mode(HUD.PAID_SHIFT, job), _close_yard)


func _close_yard() -> void:
	if _yard_from_depot:
		_slot_career = Career.new(Career.slot_path(career_path, _slot))
		_depot()
	else:
		_show_home()


func _challenges() -> void:
	_yard_from_depot = false
	var parent := _new_page(Page.YARD)
	var menu: Control = load("res://scripts/challenges.gd").new()
	menu.custom_minimum_size = get_viewport_rect().size - Vector2(40, 32)
	parent.add_child(menu)
	menu.setup(func(job: Dictionary) -> void: _start_mode(HUD.PAID_SHIFT, job), _show_home, Handling.read(_options))
