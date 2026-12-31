extends Control

signal job_selected(index: int)
signal leave_booked
signal tow_requested
signal practise_requested(lesson: String)
signal contract_selected(id: String)
signal dealer_purchase(profile: int, trade: bool)
signal dealer_truck_selected(index: int)
signal dealer_upgrade(id: String)
signal dealer_paint(index: int)
signal dealer_service
signal action_pressed
signal truck_pressed
signal sound_pressed
signal music_pressed
signal pause_pressed
signal camera_pressed
signal dispatch_pressed
signal clock_out_pressed
signal dock_stamp_pressed
signal rush_answered(accept: bool)
signal android_back
signal safe_area_changed
signal main_menu_pressed
signal ghost_pressed
signal hints_pressed
signal orientation_start_pressed
signal orientation_skip_pressed
signal trial_truck_selected(profile: int)

const Contracts := preload("res://scripts/contracts.gd")
const JobBoard := preload("res://scripts/job_board.gd")
const Career := preload("res://scripts/career.gd")
const Economy := preload("res://scripts/career_economy.gd")
const Truck := preload("res://scripts/truck.gd")
const ContractMap := preload("res://scripts/contract_map.gd")
const ScreenInsets := preload("res://scripts/screen_insets.gd")
const PaidShift := preload("res://scripts/paid_shift.gd")
const GradeStars := preload("res://scripts/grade_stars.gd")
const MedalArt := preload("res://scripts/medal_art.gd")
const Clients := preload("res://scripts/clients.gd")
const Holt := preload("res://scripts/holt.gd")
const StandingPips := preload("res://scripts/standing_pips.gd")
const ConditionIcon := preload("res://scripts/condition_icon.gd")
const TruckPaint := preload("res://art/kit/truck_paint.gd")
const UPGRADE_TITLES := {
	"fork_camera": "Fork camera", "fork_laser": "Fork laser", "blue_spot": "Blue spot",
	"grip_tires": "Grip tires", "quiet_drive": "Quiet drive",
}
const UPGRADE_WIDTH := 300
const FLEET_NAMES := {
	Truck.STARTER: "Mini Electric", Truck.COMPACT: "Compact", Truck.COUNTERBALANCE: "LPG",
	Truck.REACH: "Reach", Truck.PNEUMATIC: "Diesel",
	Truck.ROUGH_NIMBLE: "Nimble", Truck.ROUGH_HEAVY: "Heavy", Truck.STAND_UP: "Stand-up",
	Truck.INDUSTRIAL: "Heavy Diesel", Truck.HANDLER: "Container",
}
const DISPATCH_ART := preload("res://art/menu/dispatch-office.jpg")
const FIRST_LESSON := 3
const SWITCHBACK := 6
const FORK_FIT := 7
const PAID_SHIFT := 8
const DRIVE_LOCK_LESSON := 13
const REACH_LESSON := 14
const STAMP_LESSON := 15
const LOCKS_LESSON := 16
const LESSON_INDICES := [FIRST_LESSON, FIRST_LESSON + 1, FIRST_LESSON + 2, FORK_FIT,
	DRIVE_LOCK_LESSON, REACH_LESSON, STAMP_LESSON, LOCKS_LESSON]
## Practice menu labels, in LESSON_INDICES order. Shift hints name lessons by these.
const LESSON_LABELS := ["Reverse", "Floor lift", "Shelf lift", "Fork fit",
	"Drive lock", "Reach slide", "Trailer stamp", "Container locks"]
## Lessons that pick their own truck.
const FIXED_TRUCK_LESSONS := [FORK_FIT, REACH_LESSON, STAMP_LESSON, LOCKS_LESSON]
const SITE_TRIALS := [9, 10, 11, 12]
const TRIAL_INDICES := [0, 1, 2, SWITCHBACK, 9, 10, 11, 12]
## Short truck names for the Time trials truck row.
const TRIAL_TRUCK_NAMES := {
	Truck.COUNTERBALANCE: "LPG", Truck.COMPACT: "Compact", Truck.STARTER: "Mini", Truck.REACH: "Reach",
	Truck.PNEUMATIC: "Diesel", Truck.ROUGH_HEAVY: "Heavy", Truck.ROUGH_NIMBLE: "Nimble",
	Truck.STAND_UP: "Stand-up", Truck.INDUSTRIAL: "Heavy Diesel", Truck.HANDLER: "Handler",
}
const PANEL_COLOUR := Color(0.06, 0.105, 0.145, 0.91)
const MENU_COLOUR := Color(0.06, 0.105, 0.145)
const TEXT_COLOUR := Color(1.0, 0.97, 0.90)
const BOARD_MUTED := Color("BECBD3")
const BOARD_ACCENT := Color("F0C747")
const BOARD_CARD := Color("273C4C")
# Holt Lifting's green, lightened to read on the board card.
const HOLT_TEXT := Color("9CD3A8")
# Good, warning, loss, info and a Dispatch radio call.
const NOTICE_COLOURS: Array[Color] = [Color("F0C747"), Color("EE9F32"), Color("E2553F"), Color("7FB6E3"),
	Color("6FCFA4")]
const PROMPT_COLOUR := Color("E8B923")
# Wide enough for Job board, Clients, Dealer and Main menu in one row.
const LOBBY_WIDTH := 330
const NOTE_PAPER := Color("F2ECDC")
const NOTE_INK := Color("22303A")
const NOTE_FROM := Color("7A6648")
enum Status { DISPATCH, ACTIVE, PAUSE, RESULTS }
enum CareerPage { LOBBY, JOB_BOARD, DEALER, CLIENTS }

var _floor: Button
var _raised: Button
var _yard: Button
var _switchback: Button
var _practice: Button
var _contracts: Button
var _trials: Button
var _trial_jobs: HBoxContainer
var _site_jobs: HBoxContainer
var _course_buttons: Dictionary[int, Button] = {}
var _trial_trucks: HBoxContainer
var _truck_buttons: Dictionary[int, Button] = {}
var _lessons: GridContainer
var _lesson_buttons: Array[Button]
var _truck: Button
var _sound: Button
var _music: Button
var _pause_music: Button
var _music_available := false
var _main_menu: Button
var _race_pause: Button
var _dock_stamp: Button
var _rush_panel: PanelContainer
var _rush_text: Label
var _rush_accept: Button
var _rush_decline: Button
var _pause: Button
var _restart: Button
var _leave_booked: Button
var _tow: Button
var _clock_out: Button
var _camera: Button
var _dispatch_exit: Button
var _action: Button
var _race_again: Button
var _objective: Label
var _clock: Label
var _career_panel: VBoxContainer
var _contract_buttons: Array[Button]
var _offer_ids: Array
var _career_note: Label
var _board_summary: Label
var _job_title: Label
var _job_customer: Label
var _job_load: Label
var _job_pay: Label
var _job_brief: Label
var _job_warning: Label
var _job_best: HBoxContainer
var _job_best_stars: GradeStars
var _job_best_text: Label
var _invoice_stars: GradeStars
var _career_page := CareerPage.LOBBY
var _office: TextureRect
var _lobby_summary: Label
var _job_board: Button
var _job_standing: StandingPips
var _job_priority: Label
var _job_holt: Label
var _job_event: Label
var _job_condition: HBoxContainer
var _condition_icon: ConditionIcon
var _condition_text: Label
var _clients_button: Button
var _clients_panel: VBoxContainer
var _clients_summary: Label
var _client_rows: VBoxContainer
var _message_rows: VBoxContainer
var _message_card: PanelContainer
var _message_lines: VBoxContainer
var _dealer_page: HBoxContainer
var _dealer_panel: VBoxContainer
var _upgrade_panel: VBoxContainer
var _upgrade_title: Label
## Condition readout and Service button for the truck in use.
var _care_row: HBoxContainer
var _condition_label: Label
var _wear_note: Label
var _service: Button
var _upgrade_buttons: Dictionary[String, Button]
var _paint_label: Label
var _swatches: Array[Button] = []
var _dealer_scroll: ScrollContainer
var _dealer_offers: VBoxContainer
var _dealer: Button
var _dealer_note: Label
var _buy: Button
var _trade: Button
var _counterbalance_offer: HBoxContainer
var _buy_counterbalance: Button
var _reach_offer: HBoxContainer
var _buy_reach: Button
var _pneumatic_offer: HBoxContainer
var _buy_pneumatic: Button
var _specialist_offers: Dictionary[int, HBoxContainer]
var _specialist_buttons: Dictionary[int, Button]
var _fleet_buttons: Dictionary[int, Button]
var _dealer_allowed := false
var _dispatch_mode_locked := false
var _site_plan: ContractMap
var _dispatch: HBoxContainer
var _dispatch_panel: PanelContainer
var _dispatch_details: VBoxContainer
var _header: MarginContainer
var _race_header: HBoxContainer
var _race_details: VBoxContainer
var _modal: ColorRect
var _modal_details: VBoxContainer
var _notice_panel: PanelContainer
var _notice_icon: Control
var _notice_text: Label
var _notice_tag: Label
var _notice_from: Label
var _notice_kind := -1
var _status := Status.DISPATCH
var _medal_targets: HBoxContainer
var _target_times: Array[Label] = []
var _medal_result: HBoxContainer
var _result_badge: TextureRect
var _result_text: Label
var _trial_extras: HBoxContainer
var _tally_counts: Array[Label] = []
var _tally_total: Label
var _ghost: Button
var _pause_ghost: Button
var _safe_insets := Vector4.ZERO
var _orientation_card: PanelContainer
var _orientation_offered := false
var _start_orientation: Button
var _skip_orientation: Button
var _prompt_panel: PanelContainer
var _prompt_step: Label
var _prompt_text: Label
var _pause_hints: Button
var _hints_option := false
var _practise: Button
var _practise_lesson := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_office = TextureRect.new()
	_office.texture = DISPATCH_ART
	_office.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_office.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_office.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_office.hide()
	add_child(_office)
	_office.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_message_card()

	_header = MarginContainer.new()
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_header)
	_header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	var top := _column(_header)
	_build_dispatch(top)
	_build_race_header(top)
	_build_prompt(top)
	_build_notice(top)
	_build_modal()

	_objective = Label.new()
	_objective.add_theme_color_override("font_color", TEXT_COLOUR)
	_objective.add_theme_font_size_override("font_size", 17)
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dispatch_details.add_child(_objective)
	_clock = Label.new()
	_clock.add_theme_color_override("font_color", TEXT_COLOUR)
	_clock.add_theme_font_size_override("font_size", 14)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dispatch_details.add_child(_clock)
	_lobby_summary = Label.new()
	_lobby_summary.add_theme_color_override("font_color", TEXT_COLOUR)
	_lobby_summary.add_theme_font_size_override("font_size", 17)
	_lobby_summary.hide()
	_dispatch_details.add_child(_lobby_summary)

	resized.connect(_update_margins)
	_update_margins()
	if OS.get_name() == "Android":
		# A half turn can move a cutout without changing the viewport dimensions.
		var safe_area_clock := Timer.new()
		safe_area_clock.wait_time = 0.25
		safe_area_clock.timeout.connect(_check_safe_area)
		add_child(safe_area_clock)
		safe_area_clock.start()


func _build_dispatch(parent: Control) -> void:
	_dispatch_panel = _panel(parent, PANEL_COLOUR)
	_dispatch_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_dispatch_panel.custom_minimum_size.x = 440.0
	var column := _column(_dispatch_panel)
	_dispatch_details = _column(column)
	_medal_targets = _medal_row(column)
	for tier: int in [MedalArt.GOLD, MedalArt.SILVER, MedalArt.BRONZE]:
		_medal_targets.add_child(MedalArt.icon(tier))
		_target_times.append(_medal_label(_medal_targets, 15))
	_medal_targets.hide()
	_dispatch = _row(column)
	var group := ButtonGroup.new()
	_contracts = _job_button(_dispatch, "Contracts", group, PAID_SHIFT)
	_practice = _job_button(_dispatch, "Practice", group, FIRST_LESSON)
	_trials = _job_button(_dispatch, "Time trials", group, 0)
	_trial_jobs = _row(column)
	var trial_group := ButtonGroup.new()
	_floor = _job_button(_trial_jobs, "Floor", trial_group, 0)
	_raised = _job_button(_trial_jobs, "Raised", trial_group, 1)
	_yard = _job_button(_trial_jobs, "Yard", trial_group, 2)
	_switchback = _job_button(_trial_jobs, "Switchback", trial_group, SWITCHBACK)
	_site_jobs = _row(column)
	_course_buttons = {0: _floor, 1: _raised, 2: _yard, SWITCHBACK: _switchback}
	var sites := ["Pine Market", "Northline", "Willow", "Port Mason"]
	for site: int in SITE_TRIALS.size():
		_course_buttons[SITE_TRIALS[site]] = _job_button(_site_jobs, sites[site], trial_group, SITE_TRIALS[site])
	for course: Button in _course_buttons.values():
		course.expand_icon = true
		course.add_theme_constant_override("icon_max_width", 20)
	# One button per truck; each course shows the ones that fit it.
	_trial_trucks = _row(column)
	var truck_group := ButtonGroup.new()
	for profile: int in Truck.PROFILES.size():
		var button := _button(_trial_trucks, TRIAL_TRUCK_NAMES[profile])
		button.toggle_mode = true
		button.button_group = truck_group
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 20)
		button.add_theme_font_size_override("font_size", 15)
		button.pressed.connect(func() -> void: trial_truck_selected.emit(profile))
		button.hide()
		_truck_buttons[profile] = button
	_trial_extras = _row(column)
	var tally := _medal_row(_trial_extras)
	tally.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for tier: int in [MedalArt.GOLD, MedalArt.SILVER, MedalArt.BRONZE]:
		tally.add_child(MedalArt.icon(tier, 20.0))
		_tally_counts.append(_medal_label(tally, 15))
		_tally_counts.back().custom_minimum_size.x = 22
	_tally_total = _medal_label(tally, 15)
	_ghost = _button(_trial_extras, "Ghost on")
	_ghost.size_flags_horizontal = Control.SIZE_SHRINK_END
	_ghost.custom_minimum_size.x = 120
	_ghost.pressed.connect(func() -> void: ghost_pressed.emit())
	_lessons = GridContainer.new()
	_lessons.columns = 4
	_lessons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_lessons)
	var lesson_group := ButtonGroup.new()
	for label: String in LESSON_LABELS:
		var lesson := _job_button(_lessons, label, lesson_group, LESSON_INDICES[_lesson_buttons.size()])
		lesson.add_theme_font_size_override("font_size", 15)
		_lesson_buttons.append(lesson)

	_build_job_board(column)
	_build_clients(column)
	_build_dealer(column)
	_build_orientation_card(column)

	var actions := _row(column)
	_truck = _button(actions, "Counterbalance")
	_truck.pressed.connect(func() -> void: truck_pressed.emit())
	_sound = _button(actions, "Effects on")
	_sound.pressed.connect(func() -> void: sound_pressed.emit())
	_music = _button(actions, "Music on")
	_music.hide()
	_music.pressed.connect(func() -> void: music_pressed.emit())
	_action = _button(actions, "Start")
	_action.pressed.connect(func() -> void: action_pressed.emit())
	_job_board = _button(actions, "Job board")
	_job_board.hide()
	_job_board.pressed.connect(_toggle_job_board)
	_clients_button = _button(actions, "Clients")
	_clients_button.hide()
	_clients_button.pressed.connect(func() -> void:
		_career_page = CareerPage.LOBBY if _career_page == CareerPage.CLIENTS else CareerPage.CLIENTS
		_show_dispatch_page())
	_dealer = _button(actions, "Dealer")
	_dealer.hide()
	_dealer.pressed.connect(func() -> void:
		if _dealer_allowed or _career_page == CareerPage.DEALER:
			_career_page = CareerPage.LOBBY if _career_page == CareerPage.DEALER else CareerPage.DEALER
			_show_dispatch_page())
	_main_menu = _button(actions, "Main menu")
	_main_menu.hide()
	_main_menu.pressed.connect(func() -> void: main_menu_pressed.emit())


func _build_job_board(parent: Control) -> void:
	_career_panel = _column(parent)
	_career_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_career_panel.add_theme_constant_override("separation", 10)
	_career_panel.hide()
	var heading := _row(_career_panel)
	var title := _board_label(heading, 30, TEXT_COLOUR)
	title.text = "Job board"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_summary = _board_label(heading, 16, BOARD_MUTED)
	_board_summary.autowrap_mode = TextServer.AUTOWRAP_OFF
	_board_summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_career_panel.add_child(scroll)
	var content := _row(scroll)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 14)
	var offers := _column(content)
	offers.custom_minimum_size.x = 222
	offers.add_theme_constant_override("separation", 5)
	var group := ButtonGroup.new()
	for slot: int in JobBoard.SIZE:
		var offer := _board_offer(offers, group)
		offer.pressed.connect(_choose_offer.bind(slot))
		_contract_buttons.append(offer)

	var card := _panel(content, BOARD_CARD)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var details := _column(card)
	details.add_theme_constant_override("separation", 4)
	var client_row := _row(details)
	client_row.add_theme_constant_override("separation", 8)
	_job_customer = _board_label(client_row, 14, BOARD_MUTED)
	_job_customer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_job_priority = _board_label(client_row, 14, BOARD_ACCENT)
	_job_priority.text = "Priority"
	_job_priority.autowrap_mode = TextServer.AUTOWRAP_OFF
	_job_standing = StandingPips.new(10.0)
	client_row.add_child(_job_standing)
	var title_row := _row(details)
	title_row.add_theme_constant_override("separation", 12)
	_job_title = _board_label(title_row, 25, TEXT_COLOUR)
	_job_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_job_best = _row(title_row)
	_job_best.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_job_best.add_theme_constant_override("separation", 7)
	_job_best_text = _board_label(_job_best, 15, BOARD_MUTED)
	_job_best_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_job_best_stars = GradeStars.new(16.0)
	_job_best.add_child(_job_best_stars)
	_job_best.hide()
	_job_holt = _board_label(details, 15, HOLT_TEXT)
	_job_holt.hide()
	_job_event = _board_label(details, 15, BOARD_ACCENT)
	_job_event.text = "Possible extra work"
	_job_event.hide()
	_job_condition = _row(details)
	_job_condition.add_theme_constant_override("separation", 7)
	_condition_icon = ConditionIcon.new(17.0)
	_condition_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_job_condition.add_child(_condition_icon)
	_condition_text = _board_label(_job_condition, 15, BOARD_ACCENT)
	_condition_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_job_condition.hide()
	_job_load = _board_label(details, 16, TEXT_COLOUR)
	var preview := _row(details)
	preview.add_theme_constant_override("separation", 10)
	var terms := _column(preview)
	terms.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	terms.add_theme_constant_override("separation", 4)
	_job_pay = _board_label(terms, 21, BOARD_ACCENT)
	_career_note = _board_label(terms, 15, TEXT_COLOUR)
	_career_note.add_theme_constant_override("line_spacing", 5)
	_job_warning = _board_label(terms, 15, BOARD_ACCENT)
	_job_warning.hide()

	_site_plan = ContractMap.new()
	_site_plan.custom_minimum_size = Vector2(152, 134)
	_site_plan.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_site_plan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(_site_plan)
	_job_brief = _board_label(details, 15, BOARD_MUTED)
	_job_brief.add_theme_constant_override("line_spacing", 4)


func _board_label(parent: Control, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _board_offer(parent: Control, group: ButtonGroup) -> Button:
	var offer := _button(parent, "")
	offer.custom_minimum_size.y = 55
	offer.toggle_mode = true
	offer.button_group = group
	var colours := {
		"normal": BOARD_CARD, "hover": BOARD_CARD.lightened(0.12),
		"pressed": BOARD_ACCENT, "hover_pressed": BOARD_ACCENT.lightened(0.1),
		"disabled": BOARD_CARD.darkened(0.25),
	}
	for state: String in colours:
		var style := _panel_style(colours[state])
		style.content_margin_top = 3
		style.content_margin_bottom = 3
		offer.add_theme_stylebox_override(state, style)
	var lines := _column(offer)
	lines.name = "Lines"
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lines.offset_left = 12
	lines.offset_right = -10
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 3)
	var title := _board_label(lines, 17, TEXT_COLOUR)
	title.name = "Title"
	var terms := _board_label(lines, 14, BOARD_MUTED)
	terms.name = "Terms"
	for label: Label in [title, terms]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return offer


func _set_board_offer(offer: Button, title: String, terms: String, selected: bool) -> void:
	offer.accessibility_name = "%s, %s" % [title, terms]
	offer.set_pressed_no_signal(selected)
	var title_label: Label = offer.get_node("Lines/Title")
	title_label.text = title
	title_label.add_theme_color_override("font_color", MENU_COLOUR if selected and not offer.disabled else TEXT_COLOUR)
	var terms_label: Label = offer.get_node("Lines/Terms")
	terms_label.text = terms
	terms_label.add_theme_color_override("font_color", MENU_COLOUR if selected and not offer.disabled else BOARD_MUTED)


func _build_dealer(parent: Control) -> void:
	_dealer_page = _row(parent)
	_dealer_page.add_theme_constant_override("separation", 14)
	_dealer_page.hide()
	_dealer_panel = _column(_dealer_page)
	_dealer_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dealer_note = Label.new()
	_dealer_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dealer_note.add_theme_color_override("font_color", TEXT_COLOUR)
	_dealer_note.add_theme_font_size_override("font_size", 14)
	_dealer_panel.add_child(_dealer_note)
	_dealer_scroll = ScrollContainer.new()
	_dealer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_dealer_panel.add_child(_dealer_scroll)
	_dealer_offers = _column(_dealer_scroll)
	_dealer_offers.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var actions := _row(_dealer_offers)
	_buy = _button(actions, "Buy · " + _money(Career.COMPACT_PRICE))
	_buy.pressed.connect(func() -> void: dealer_purchase.emit(Truck.COMPACT, false))
	_trade = _button(actions, "Trade Mini · " + _money(Career.COMPACT_PRICE - Career.MINI_TRADE))
	_trade.pressed.connect(func() -> void: dealer_purchase.emit(Truck.COMPACT, true))
	_counterbalance_offer = _row(_dealer_offers)
	_dealer_spec(_counterbalance_offer, "LPG Counterbalance · %d kg" % Truck.PROFILES[Truck.COUNTERBALANCE].capacity)
	_buy_counterbalance = _button(_counterbalance_offer, "Buy Counterbalance · " + _money(Career.COUNTERBALANCE_PRICE))
	_buy_counterbalance.pressed.connect(func() -> void: dealer_purchase.emit(Truck.COUNTERBALANCE, false))
	_reach_offer = _row(_dealer_offers)
	_dealer_spec(_reach_offer, "Reach · %d kg · %.1f m lift" % [
		Truck.PROFILES[Truck.REACH].capacity, Truck.PROFILES[Truck.REACH].lift])
	_buy_reach = _button(_reach_offer, "Buy Reach · " + _money(Career.REACH_PRICE))
	_buy_reach.pressed.connect(func() -> void: dealer_purchase.emit(Truck.REACH, false))
	_pneumatic_offer = _row(_dealer_offers)
	_dealer_spec(_pneumatic_offer, "Pneumatic diesel · %d kg · Wet yards" % Truck.PROFILES[Truck.PNEUMATIC].capacity)
	_buy_pneumatic = _button(_pneumatic_offer, "Buy Diesel · " + _money(Career.PNEUMATIC_PRICE))
	_buy_pneumatic.pressed.connect(func() -> void: dealer_purchase.emit(Truck.PNEUMATIC, false))
	_build_specialist_offer(Truck.ROUGH_NIMBLE, "Nimble · 1,650 kg · Mud lanes", Career.TIMBER_NIMBLE_PRICE)
	_build_specialist_offer(Truck.ROUGH_HEAVY, "Heavy · 2,600 kg · Gravel haul", Career.TIMBER_HEAVY_PRICE)
	_build_specialist_offer(Truck.STAND_UP, "Stand-up · 800 kg · Dock work", Career.STAND_UP_PRICE)
	_build_specialist_offer(Truck.INDUSTRIAL, "Heavy Diesel · 7,500 kg at 0.60 m", Economy.price(Truck.INDUSTRIAL))
	_build_specialist_offer(Truck.HANDLER, "Empty Container Handler · 6.05 m lift", Economy.price(Truck.HANDLER))
	var fleet := GridContainer.new()
	fleet.columns = 4
	fleet.add_theme_constant_override("h_separation", 5)
	fleet.add_theme_constant_override("v_separation", 5)
	_dealer_panel.add_child(fleet)
	for profile: int in FLEET_NAMES:
		var button := _button(fleet, FLEET_NAMES[profile])
		button.accessibility_name = Truck.PROFILES[profile].name
		button.pressed.connect(func() -> void: dealer_truck_selected.emit(profile))
		_fleet_buttons[profile] = button
	_build_upgrades(_dealer_page)


## Upgrades and paint for the truck in use, beside the dealer's stock.
func _build_upgrades(parent: Control) -> void:
	_upgrade_panel = _column(parent)
	_upgrade_panel.custom_minimum_size.x = UPGRADE_WIDTH
	_upgrade_panel.add_theme_constant_override("separation", 6)
	_upgrade_title = _board_label(_upgrade_panel, 17, BOARD_ACCENT)
	_care_row = _row(_upgrade_panel)
	_condition_label = _board_label(_care_row, 15, TEXT_COLOUR)
	_condition_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_condition_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_service = _button(_care_row, "Service")
	_service.size_flags_horizontal = Control.SIZE_SHRINK_END
	_service.custom_minimum_size.x = 130
	_service.add_theme_font_size_override("font_size", 15)
	_service.pressed.connect(func() -> void: dealer_service.emit())
	_wear_note = _board_label(_upgrade_panel, 14, NOTICE_COLOURS[1])
	_wear_note.text = "Lift slower, costs more to run"
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_upgrade_panel.add_child(grid)
	for id: String in Economy.UPGRADES:
		var button := _button(grid, UPGRADE_TITLES[id])
		button.custom_minimum_size.y = 52
		button.add_theme_font_size_override("font_size", 15)
		button.pressed.connect(func() -> void: dealer_upgrade.emit(id))
		_upgrade_buttons[id] = button
	var paint := _row(_upgrade_panel)
	paint.add_theme_constant_override("separation", 6)
	_paint_label = _board_label(paint, 15, TEXT_COLOUR)
	_paint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_paint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for index: int in 4:
		var swatch := Button.new()
		swatch.focus_mode = Control.FOCUS_NONE
		swatch.custom_minimum_size = Vector2(44, 44)
		swatch.pressed.connect(func() -> void: dealer_paint.emit(index))
		paint.add_child(swatch)
		_swatches.append(swatch)


func _show_upgrades(career: Career) -> void:
	var profile := career.truck()
	var kit := career.truck_kit(profile)
	_upgrade_title.text = "%s upgrades" % FLEET_NAMES[profile]
	for id: String in _upgrade_buttons:
		var button := _upgrade_buttons[id]
		var price := Economy.upgrade_price(id, profile)
		var fitted: bool = id in kit.upgrades
		button.text = "%s\n%s" % [UPGRADE_TITLES[id], "Fitted" if fitted else _money(price)]
		button.disabled = fitted or career.cash() < price
		if fitted:
			button.add_theme_color_override("font_disabled_color", BOARD_ACCENT)
		else:
			button.remove_theme_color_override("font_disabled_color")
		button.accessibility_name = "%s %s" % [UPGRADE_TITLES[id], "fitted" if fitted else "for " + _money(price)]
	var condition: int = kit.condition
	var service := career.service_price(profile)
	_condition_label.text = "Condition %d%%" % condition
	_wear_note.visible = condition < Economy.WEAR_FLOOR
	_condition_label.add_theme_color_override("font_color",
		TEXT_COLOUR if condition >= Economy.WEAR_FLOOR else NOTICE_COLOURS[1])
	_service.text = "Service\n%s" % ("Done" if condition >= 100 else _money(service))
	_service.disabled = condition >= 100 or career.cash() < service
	_service.accessibility_name = "Service, condition %d%%%s" % [condition,
		"" if condition >= 100 else ", for " + _money(service)]
	var price := Economy.paint_price(profile)
	_paint_label.text = "Paint · " + _money(price)
	for index: int in _swatches.size():
		var swatch := _swatches[index]
		swatch.visible = index < TruckPaint.count(profile)
		if not swatch.visible:
			continue
		var current: bool = kit.paint == index
		var colour := TruckPaint.colour(profile, index)
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			swatch.add_theme_stylebox_override(state, _swatch_style(colour, current, state == "hover"))
		swatch.disabled = current or career.cash() < price
		swatch.modulate.a = 1.0 if current or career.cash() >= price else 0.45
		swatch.accessibility_name = "%s paint%s" % [TruckPaint.colour_name(profile, index),
			", current" if current else " for " + _money(price)]


func _swatch_style(colour: Color, current: bool, hover: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = colour.lightened(0.08) if hover else colour
	style.set_corner_radius_all(7)
	style.set_border_width_all(3 if current else 1)
	style.border_color = TEXT_COLOUR if current else MENU_COLOUR
	return style


func _build_specialist_offer(profile: int, spec: String, price: int) -> void:
	var row := _row(_dealer_offers)
	_specialist_offers[profile] = row
	_dealer_spec(row, spec)
	var button := _button(row, "Buy · " + _money(price))
	button.accessibility_name = "Buy %s for %s" % [Truck.PROFILES[profile].name, _money(price)]
	button.pressed.connect(func() -> void: dealer_purchase.emit(profile, false))
	_specialist_buttons[profile] = button


func _update_specialist_offer(career: Career, profile: int) -> void:
	_specialist_offers[profile].visible = career.day() >= Economy.dealer_day(profile) and not career.owns(profile)
	_specialist_buttons[profile].disabled = career.cash() < Economy.price(profile)


func _dealer_spec(row: HBoxContainer, text: String) -> void:
	var label := _board_label(row, 15, TEXT_COLOUR)
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _show_dispatch_page() -> void:
	var lobby := _career_page == CareerPage.LOBBY
	var board := _career_page == CareerPage.JOB_BOARD
	var dealer := _career_page == CareerPage.DEALER
	var clients := _career_page == CareerPage.CLIENTS
	_career_panel.visible = board
	_clients_panel.visible = clients
	_dealer_page.visible = dealer
	_clock.hide()
	_objective.visible = not board and not clients
	_message_card.visible = lobby and _message_lines.get_child_count() > 0
	_action.visible = board
	if board:
		_action.add_theme_stylebox_override("normal", _panel_style(BOARD_ACCENT))
		_action.add_theme_stylebox_override("hover", _panel_style(BOARD_ACCENT.lightened(0.1)))
		_action.add_theme_stylebox_override("pressed", _panel_style(BOARD_ACCENT.darkened(0.17)))
		_action.add_theme_color_override("font_color", MENU_COLOUR)
		_action.add_theme_color_override("font_hover_color", MENU_COLOUR)
		_action.add_theme_color_override("font_pressed_color", MENU_COLOUR)
	else:
		_reset_board_action()
	_lobby_summary.visible = lobby
	_orientation_card.visible = lobby and _orientation_offered
	_job_board.visible = not dealer and not clients and not (lobby and _orientation_offered)
	_job_board.text = "Job board" if lobby else "Back to Dispatch"
	_clients_button.visible = clients or (lobby and not _orientation_offered and not _job_board.disabled)
	_clients_button.text = "Back to Dispatch" if clients else "Clients"
	_dealer.visible = not board and not clients
	_dealer.text = "Back to Dispatch" if dealer else "Dealer"
	_dealer.disabled = not _dealer_allowed and not dealer
	_main_menu.visible = _dispatch_mode_locked and lobby
	_dispatch_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if lobby else Control.SIZE_SHRINK_CENTER
	_dispatch_panel.custom_minimum_size.x = LOBBY_WIDTH if lobby else 440
	if dealer and _upgrade_panel.visible:
		_dispatch_panel.custom_minimum_size.x = 440 + UPGRADE_WIDTH + 14
	_objective.text = "Dispatch" if lobby else "Dealer"
	_objective.add_theme_font_size_override("font_size", 37 if lobby else 22)
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if lobby else HORIZONTAL_ALIGNMENT_CENTER
	_update_margins()


func _reset_board_action() -> void:
	_action.remove_theme_stylebox_override("normal")
	_action.remove_theme_stylebox_override("hover")
	_action.remove_theme_stylebox_override("pressed")
	_action.remove_theme_color_override("font_color")
	_action.remove_theme_color_override("font_hover_color")
	_action.remove_theme_color_override("font_pressed_color")


func close_dispatch_page() -> bool:
	if _career_page == CareerPage.LOBBY:
		return false
	_career_page = CareerPage.LOBBY
	_show_dispatch_page()
	return true


func open_job_board() -> void:
	_career_page = CareerPage.JOB_BOARD
	_show_dispatch_page()


## Today's messages, pinned beside the Dispatch panel like a note from the site.
func _build_message_card() -> void:
	_message_card = PanelContainer.new()
	_message_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := _panel_style(NOTE_PAPER)
	paper.set_corner_radius_all(3)
	paper.content_margin_left = 14
	paper.content_margin_right = 14
	paper.content_margin_top = 10
	paper.content_margin_bottom = 12
	paper.border_width_top = 5
	paper.border_color = BOARD_ACCENT
	paper.shadow_color = Color(0, 0, 0, 0.35)
	paper.shadow_size = 6
	paper.shadow_offset = Vector2(2, 3)
	_message_card.add_theme_stylebox_override("panel", paper)
	_message_card.hide()
	_office.add_child(_message_card)
	var column := _column(_message_card)
	column.add_theme_constant_override("separation", 6)
	var heading := _board_label(column, 13, NOTE_FROM)
	heading.text = "MESSAGES"
	_message_lines = _column(column)
	_message_lines.add_theme_constant_override("separation", 9)


func _show_messages(career: Career) -> void:
	for child: Node in _message_lines.get_children():
		_message_lines.remove_child(child)
		child.queue_free()
	for message: Dictionary in career.todays_messages():
		var entry := _column(_message_lines)
		entry.add_theme_constant_override("separation", 1)
		var from := _board_label(entry, 13, NOTE_FROM)
		from.text = message.from
		var text := _board_label(entry, 15, NOTE_INK)
		text.text = message.text
		text.add_theme_constant_override("line_spacing", 2)
	# The card sits outside any container, so it shrinks to its new content by hand.
	_message_card.reset_size.call_deferred()


func _build_clients(parent: Control) -> void:
	_clients_panel = _column(parent)
	_clients_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_clients_panel.add_theme_constant_override("separation", 10)
	_clients_panel.hide()
	var heading := _row(_clients_panel)
	var title := _board_label(heading, 30, TEXT_COLOUR)
	title.text = "Clients"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clients_summary = _board_label(heading, 16, BOARD_MUTED)
	_clients_summary.autowrap_mode = TextServer.AUTOWRAP_OFF
	_clients_summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_clients_panel.add_child(scroll)
	var content := _row(scroll)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 14)
	_client_rows = _column(content)
	_client_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_client_rows.size_flags_stretch_ratio = 1.1
	_client_rows.add_theme_constant_override("separation", 5)
	var history := _panel(content, BOARD_CARD)
	history.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	history.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var log_column := _column(history)
	log_column.add_theme_constant_override("separation", 6)
	_board_label(log_column, 18, TEXT_COLOUR).text = "Messages"
	_message_rows = _column(log_column)
	_message_rows.add_theme_constant_override("separation", 8)


func _show_clients(career: Career) -> void:
	_clients_summary.text = "Day %d   ·   Cash %s" % [career.day(), _money(career.cash())]
	for rows: VBoxContainer in [_client_rows, _message_rows]:
		for child: Node in rows.get_children():
			rows.remove_child(child)
			child.queue_free()
	for customer: String in career.clients():
		var card := _panel(_client_rows, BOARD_CARD)
		var lines := _column(card)
		lines.add_theme_constant_override("separation", 2)
		var top := _row(lines)
		top.add_theme_constant_override("separation", 8)
		var title := _board_label(top, 16, TEXT_COLOUR)
		title.text = customer
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var level := career.standing(customer)
		var pips := StandingPips.new(11.0)
		pips.level = level
		pips.accessibility_name = "Standing %d of %d" % [level, Clients.TOP]
		top.add_child(pips)
		var next := _board_label(lines, 13, BOARD_MUTED)
		next.text = Clients.next_step(level)
		if career.quiet(customer):
			next.text += "   ·   Quiet for now"
			next.add_theme_color_override("font_color", NOTICE_COLOURS[1])
	_show_holt(career.holt_record())
	var newest_first := career.messages().duplicate()
	newest_first.reverse()
	for message: Dictionary in newest_first:
		var entry := _column(_message_rows)
		entry.add_theme_constant_override("separation", 1)
		_board_label(entry, 13, BOARD_MUTED).text = "Day %d   ·   %s" % [message.day, message.from]
		_board_label(entry, 15, TEXT_COLOUR).text = message.text
	if newest_first.is_empty():
		_board_label(_message_rows, 15, BOARD_MUTED).text = "No messages yet."


## Holt Lifting's record against you, at the end of the client list once you've met them.
func _show_holt(record: Dictionary) -> void:
	if record.values().all(func(count: int) -> bool: return count == 0):
		return
	var card := _panel(_client_rows, BOARD_CARD)
	card.name = "HoltRecord"
	var lines := _column(card)
	lines.add_theme_constant_override("separation", 2)
	var top := _row(lines)
	top.add_theme_constant_override("separation", 8)
	var title := _board_label(top, 16, HOLT_TEXT)
	title.text = Holt.NAME
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tag := _board_label(top, 13, BOARD_MUTED)
	tag.text = "Rival firm"
	tag.autowrap_mode = TextServer.AUTOWRAP_OFF
	_board_label(lines, 13, TEXT_COLOUR).text = "Quoted jobs   ·   You %d   ·   Holt %d" % [
		record.quotes_won, record.quotes_lost]
	var crews := _board_label(lines, 13, TEXT_COLOUR)
	crews.text = "Two-crew shifts   ·   You %d   ·   Holt %d" % [record.crews_won, record.crews_lost]
	if record.crews_tied > 0:
		crews.text += "   ·   Tied %d" % record.crews_tied


func _build_orientation_card(parent: Control) -> void:
	_orientation_card = _panel(parent, BOARD_CARD)
	var card := _column(_orientation_card)
	card.add_theme_constant_override("separation", 3)
	_board_label(card, 22, TEXT_COLOUR).text = "Orientation"
	_board_label(card, 15, TEXT_COLOUR).text = "Learn the controls with one pallet at Cedar"
	_board_label(card, 17, BOARD_ACCENT).text = "Untimed   ·   %s" % _money(150)
	var choices := _row(card)
	_start_orientation = _button(choices, "Start orientation")
	_start_orientation.size_flags_stretch_ratio = 2.0
	_start_orientation.add_theme_stylebox_override("normal", _panel_style(BOARD_ACCENT))
	_start_orientation.add_theme_stylebox_override("hover", _panel_style(BOARD_ACCENT.lightened(0.1)))
	_start_orientation.add_theme_stylebox_override("pressed", _panel_style(BOARD_ACCENT.darkened(0.17)))
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		_start_orientation.add_theme_color_override(colour, MENU_COLOUR)
	_start_orientation.pressed.connect(func() -> void: orientation_start_pressed.emit())
	_skip_orientation = _button(choices, "Skip")
	_skip_orientation.pressed.connect(func() -> void: orientation_skip_pressed.emit())
	_orientation_card.hide()


func _toggle_job_board() -> void:
	_career_page = CareerPage.JOB_BOARD if _career_page == CareerPage.LOBBY else CareerPage.LOBBY
	_show_dispatch_page()


func advance_dispatch_page() -> bool:
	if _career_page == CareerPage.LOBBY and not _job_board.disabled:
		_toggle_job_board()
		return true
	return _career_page != CareerPage.JOB_BOARD


func _build_race_header(parent: Control) -> void:
	_race_header = _row(parent)
	_race_details = _column(_panel(_race_header, PANEL_COLOUR))
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_race_header.add_child(spacer)
	# The rush question sits up top between the status panel and pause, clear of the truck.
	_build_rush(_race_header)
	_race_header.add_child(spacer.duplicate())
	_dock_stamp = _button(_race_header, "Stamp manifest")
	_dock_stamp.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_dock_stamp.pressed.connect(func() -> void: dock_stamp_pressed.emit())
	_dock_stamp.hide()
	_race_pause = _button(_race_header, "||" if OS.has_feature("web") else "Ⅱ")
	_race_pause.accessibility_name = "Pause"
	_race_pause.tooltip_text = "Pause"
	_race_pause.custom_minimum_size.x = 45
	_race_pause.size_flags_horizontal = Control.SIZE_SHRINK_END
	_race_pause.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_race_pause.add_theme_font_size_override("font_size", 21)
	for state: String in ["normal", "hover", "pressed"]:
		var colour := PANEL_COLOUR if state == "normal" else PANEL_COLOUR.lightened(0.18)
		_race_pause.add_theme_stylebox_override(state, _panel_style(colour))
	_race_pause.pressed.connect(func() -> void: pause_pressed.emit())


func _build_notice(parent: Control) -> void:
	var row := _row(parent)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_notice_panel = _panel(row, PANEL_COLOUR)
	_notice_panel.hide()
	var line := _row(_notice_panel)
	line.add_theme_constant_override("separation", 9)
	_notice_icon = Control.new()
	_notice_icon.custom_minimum_size = Vector2(22, 22)
	_notice_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_notice_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_icon.draw.connect(func() -> void: _draw_notice_icon(_notice_icon, _notice_kind))
	line.add_child(_notice_icon)
	var words := _column(line)
	words.add_theme_constant_override("separation", 0)
	_notice_from = _radio_label(words)
	_notice_text = _board_label(words, 17, TEXT_COLOUR)
	_notice_tag = _board_label(words, 14, NOTICE_COLOURS[PaidShift.Notice.GOOD])
	for label: Label in [_notice_text, _notice_tag]:
		label.autowrap_mode = TextServer.AUTOWRAP_OFF


func _build_rush(parent: Control) -> void:
	_rush_panel = _panel(parent, PANEL_COLOUR)
	_rush_panel.add_theme_stylebox_override("panel", _radio_style())
	_rush_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_rush_panel.hide()
	var line := _row(_rush_panel)
	line.add_theme_constant_override("separation", 9)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(22, 22)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(func() -> void: _draw_notice_icon(icon, PaidShift.Notice.RADIO))
	line.add_child(icon)
	var column := _column(line)
	column.add_theme_constant_override("separation", 6)
	var words := _column(column)
	words.add_theme_constant_override("separation", 0)
	_radio_label(words).show()
	_rush_text = _board_label(words, 16, TEXT_COLOUR)
	_rush_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	var buttons := _row(column)
	buttons.add_theme_constant_override("separation", 10)
	var keys := OS.get_name() != "Android" and not DisplayServer.is_touchscreen_available()
	_rush_accept = _button(buttons, "Accept (Y)" if keys else "Accept")
	_rush_accept.pressed.connect(func() -> void: rush_answered.emit(true))
	_rush_decline = _button(buttons, "Decline (N)" if keys else "Decline")
	_rush_decline.pressed.connect(func() -> void: rush_answered.emit(false))
	var styles := {_rush_accept: [BOARD_ACCENT, MENU_COLOUR], _rush_decline: [BOARD_CARD, TEXT_COLOUR]}
	for button: Button in styles:
		var fill: Color = styles[button][0]
		var ink: Color = styles[button][1]
		button.add_theme_stylebox_override("normal", _panel_style(fill))
		button.add_theme_stylebox_override("hover", _panel_style(fill.lightened(0.1)))
		button.add_theme_stylebox_override("pressed", _panel_style(fill.darkened(0.17)))
		for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
			button.add_theme_color_override(state, ink)


## The dispatcher's extra-load question. Touch screens get plain buttons, desktops also show the keys.
func show_rush(pending: bool, rate: int) -> void:
	_rush_panel.visible = pending
	_rush_text.text = "One more pallet came in. Overtime pays %s." % _money(rate)


## The small "DISPATCH" caller line over a radio call.
func _radio_label(parent: Control) -> Label:
	var label := _board_label(parent, 13, NOTICE_COLOURS[PaidShift.Notice.RADIO])
	label.text = "DISPATCH"
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.add_theme_constant_override("line_spacing", 0)
	label.hide()
	return label


func _radio_style() -> StyleBoxFlat:
	var style := _panel_style(PANEL_COLOUR)
	style.border_color = NOTICE_COLOURS[PaidShift.Notice.RADIO]
	style.set_border_width_all(2)
	style.border_width_left = 5
	return style


func _build_prompt(parent: Control) -> void:
	var row := _row(parent)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_prompt_panel = _panel(row, PANEL_COLOUR)
	var style := _panel_style(PANEL_COLOUR)
	style.border_color = PROMPT_COLOUR
	style.set_border_width_all(2)
	style.border_width_left = 5
	style.content_margin_left = 8
	style.content_margin_right = 14
	_prompt_panel.add_theme_stylebox_override("panel", style)
	_prompt_panel.hide()
	var line := _row(_prompt_panel)
	line.add_theme_constant_override("separation", 10)
	_prompt_step = _board_label(line, 14, MENU_COLOUR)
	_prompt_step.autowrap_mode = TextServer.AUTOWRAP_OFF
	_prompt_step.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var badge := _panel_style(PROMPT_COLOUR)
	badge.set_corner_radius_all(11)
	badge.content_margin_left = 8
	badge.content_margin_right = 8
	badge.content_margin_top = 1
	badge.content_margin_bottom = 2
	_prompt_step.add_theme_stylebox_override("normal", badge)
	_prompt_text = _board_label(line, 19, TEXT_COLOUR)
	_prompt_text.autowrap_mode = TextServer.AUTOWRAP_OFF


## Orientation step line at the top, with its number. An empty text hides it.
func show_orientation(text: String, step: int, total: int) -> void:
	_prompt_panel.visible = not text.is_empty() and _status == Status.ACTIVE
	if text.is_empty():
		return
	_prompt_step.text = "%d / %d" % [mini(step + 1, total), total]
	_prompt_text.text = text
	if _status == Status.ACTIVE or _status == Status.PAUSE:
		_clock.text = "Step %d of %d   ·   Untimed" % [mini(step + 1, total), total]


func show_orientation_result(cash: int, notice: String) -> void:
	_prompt_panel.hide()
	_clock.text += "\nCash  " + _money(cash)
	if not notice.is_empty():
		_clock.text += "\n" + notice
	_dispatch_exit.text = "Dispatch" if notice.is_empty() else "Try again"


## The pause menu's Hints switch, shown in career shifts.
func show_hints(available: bool, enabled: bool) -> void:
	_hints_option = available
	_pause_hints.text = "Hints on" if enabled else "Hints off"


## Names the Practice lesson for a recent hint in the pause menu, or clears it.
func show_practise(lesson: String) -> void:
	if lesson != _practise_lesson:
		_practise_lesson = lesson
		_practise.text = "Practise: " + lesson


## Shows the front shift notice, or hides it for an empty one.
func show_notice(notice: Dictionary) -> void:
	_notice_panel.visible = not notice.is_empty() and _status == Status.ACTIVE
	if not _notice_panel.visible:
		return
	_notice_text.text = notice.text
	_notice_tag.text = notice.get("tag", "")
	_notice_tag.visible = not _notice_tag.text.is_empty()
	_notice_from.visible = notice.kind == PaidShift.Notice.RADIO
	if notice.kind != _notice_kind:
		_notice_kind = notice.kind
		var style := _panel_style(PANEL_COLOUR)
		style.border_color = NOTICE_COLOURS[_notice_kind]
		style.set_border_width_all(2)
		style.border_width_left = 5
		_notice_panel.add_theme_stylebox_override("panel", style)
		_notice_icon.queue_redraw()


func _draw_notice_icon(icon: Control, kind: int) -> void:
	if kind < 0:
		return
	var colour := NOTICE_COLOURS[kind]
	var ink := MENU_COLOUR
	var c := icon.size * 0.5
	match kind:
		PaidShift.Notice.GOOD:
			# A coin with a tick stamped in it.
			icon.draw_circle(c, 10.5, colour.darkened(0.28))
			icon.draw_circle(c, 8.8, colour)
			icon.draw_polyline(PackedVector2Array([c + Vector2(-4.5, 0.2), c + Vector2(-1.3, 3.4),
				c + Vector2(4.6, -3.2)]), ink, 2.4, true)
		PaidShift.Notice.WARNING:
			icon.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -10), c + Vector2(10.5, 8.5),
				c + Vector2(-10.5, 8.5)]), colour)
			icon.draw_line(c + Vector2(0, -4.2), c + Vector2(0, 2.4), ink, 2.4, true)
			icon.draw_circle(c + Vector2(0, 5.4), 1.4, ink)
		PaidShift.Notice.INFO:
			# A blue roundel with an ivory i.
			icon.draw_circle(c, 10.5, colour)
			icon.draw_circle(c + Vector2(0, -5.0), 1.7, TEXT_COLOUR)
			icon.draw_line(c + Vector2(0, -1.6), c + Vector2(0, 6.0), TEXT_COLOUR, 2.6, true)
		PaidShift.Notice.LOSS:
			icon.draw_circle(c, 10.5, colour)
			for direction: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
				icon.draw_line(c - direction * 4.2, c + direction * 4.2, TEXT_COLOUR, 2.4, true)
		PaidShift.Notice.RADIO:
			# A handheld radio: body, aerial and speaker slots, with two waves off the side.
			icon.draw_rect(Rect2(c + Vector2(-6.5, -4.5), Vector2(10, 15)), colour)
			icon.draw_line(c + Vector2(-4.5, -4.5), c + Vector2(-4.5, -11), colour, 2.2, true)
			for y: float in [-1.5, 1.5, 4.5]:
				icon.draw_line(c + Vector2(-4.5, y), c + Vector2(1.5, y), ink, 1.4)
			for radius: float in [4.5, 8.0]:
				icon.draw_arc(c + Vector2(3.5, -3.0), radius, -0.9, 0.5, 8, colour, 1.6, true)


func show_dock_stamp(available: bool) -> void:
	_dock_stamp.visible = available


func _build_modal() -> void:
	_modal = ColorRect.new()
	_modal.color = Color(0.04, 0.075, 0.10, 0.46)
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal)
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal.add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := _column(_panel(centre, MENU_COLOUR))
	column.custom_minimum_size.x = 218
	_modal_details = _column(column)
	_medal_result = _medal_row(_modal_details)
	_result_badge = MedalArt.icon(MedalArt.GOLD, 30.0)
	_medal_result.add_child(_result_badge)
	_result_text = _medal_label(_medal_result, 17)
	_medal_result.hide()
	_invoice_stars = GradeStars.new(28.0)
	_invoice_stars.gap = 5.0
	_invoice_stars.hide()
	_modal_details.add_child(_invoice_stars)
	_pause = _button(column, "Resume")
	_pause.pressed.connect(func() -> void: pause_pressed.emit())
	var recovery := _row(column)
	_restart = _button(recovery, "Restart")
	_tow = _button(recovery, "Tow to start")
	_tow.hide()
	_tow.pressed.connect(func() -> void: tow_requested.emit())
	_leave_booked = _button(column, "Keep job and leave")
	_leave_booked.hide()
	_leave_booked.pressed.connect(func() -> void: leave_booked.emit())
	_restart.pressed.connect(func() -> void: action_pressed.emit())
	_clock_out = _button(column, "Clock out")
	_clock_out.pressed.connect(func() -> void: clock_out_pressed.emit())
	_camera = _button(column, "Camera · Cab")
	_camera.pressed.connect(func() -> void: camera_pressed.emit())
	_pause_music = _button(column, "Music on")
	_pause_music.hide()
	_pause_ghost = _button(column, "Ghost on")
	_pause_ghost.hide()
	_pause_ghost.pressed.connect(func() -> void: ghost_pressed.emit())
	_pause_music.pressed.connect(func() -> void: music_pressed.emit())
	_pause_hints = _button(column, "Hints on")
	_pause_hints.hide()
	_pause_hints.pressed.connect(func() -> void: hints_pressed.emit())
	_practise = _button(column, "Practise")
	_practise.hide()
	_practise.pressed.connect(func() -> void:
		if practise_requested.get_connections().is_empty():
			_practise.text = "Main menu › Practice › " + _practise_lesson
		else:
			practise_requested.emit(_practise_lesson))
	_race_again = _button(column, "Race again")
	_race_again.pressed.connect(func() -> void: action_pressed.emit())
	_dispatch_exit = _button(column, "Dispatch")
	_dispatch_exit.pressed.connect(func() -> void: dispatch_pressed.emit())
	for button: Button in [_pause, _restart, _clock_out, _camera, _race_again, _dispatch_exit, _pause_ghost,
			_pause_hints, _practise]:
		button.focus_mode = Control.FOCUS_ALL


func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if _status == Status.DISPATCH and (_office.visible or _main_menu.visible):
			android_back.emit()
		else:
			pause_pressed.emit()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		android_back.emit()
	elif what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		_update_margins()


func _update_margins() -> void:
	var viewport_size := get_viewport_rect().size
	_safe_insets = ScreenInsets.get_insets(viewport_size)
	var lobby := _office.visible and _career_page == CareerPage.LOBBY
	var left := (roundi(viewport_size.x * 0.073) if lobby else 12) + ceili(_safe_insets.x)
	var right := 12 + ceili(_safe_insets.z)
	var board := _office.visible and _career_page in [CareerPage.JOB_BOARD, CareerPage.CLIENTS]
	var top := roundi(viewport_size.y * 0.31) if lobby else (18 if board else 12)
	_header.add_theme_constant_override("margin_left", left)
	_header.add_theme_constant_override("margin_right", right)
	_header.add_theme_constant_override("margin_top", top + ceili(_safe_insets.y))
	_message_card.position = Vector2(left + LOBBY_WIDTH + 18, top + ceili(_safe_insets.y))
	_message_card.custom_minimum_size.x = clampf(viewport_size.x - _message_card.position.x - right - 24, 200, 300)
	_message_card.size = Vector2.ZERO
	if board:
		_dispatch_panel.custom_minimum_size.x = minf(900, viewport_size.x - left - right)
		_header.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_header.add_theme_constant_override("margin_bottom", 12 + ceili(_safe_insets.w))
		_dispatch_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		_header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		_header.add_theme_constant_override("margin_bottom", 0)
		_dispatch_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN


func _check_safe_area() -> void:
	if ScreenInsets.get_insets(get_viewport_rect().size) != _safe_insets:
		_update_margins()
		safe_area_changed.emit()


func show_job(index: int, elapsed: float, best: float, objective: String, action: String,
		truck: Dictionary, rival_time: float, status: Status, cab_view: bool) -> void:
	var training := index in LESSON_INDICES
	if status != _status:
		_move_details(status)
		_status = status
	_dispatch_panel.visible = status == Status.DISPATCH
	_race_header.visible = status == Status.ACTIVE
	_modal.visible = status == Status.PAUSE or status == Status.RESULTS
	_objective.text = "Paused" if status == Status.PAUSE else objective
	_clock.text = _format_time(elapsed)
	if not training and (status == Status.DISPATCH or status == Status.RESULTS):
		_clock.text += "    Best  " + (_format_time(best) if best > 0 else "–")
	if rival_time > 0.0 and status == Status.RESULTS:
		_clock.text += "\nRival  " + _format_time(rival_time)
	if status == Status.DISPATCH:
		_select_tab(index)
		_objective.show()
		_clock.show()
		_reset_board_action()
		_career_panel.hide()
		_dealer.hide()
		_dealer_page.hide()
		_action.show()
		_action.disabled = false
		_truck.visible = index in LESSON_INDICES
		_truck.disabled = index in FIXED_TRUCK_LESSONS
		_truck.text = "%s (%d kg)" % [truck.name, truck.capacity]
		_action.text = action
	_pause.visible = status == Status.PAUSE
	_pause_music.visible = _music_available and status == Status.PAUSE
	_restart.visible = status == Status.PAUSE
	_clock_out.hide()
	_dispatch_exit.show()
	_dispatch_exit.text = "Dispatch"
	_camera.visible = status == Status.PAUSE
	_camera.text = "Camera · " + ("Cab" if cab_view else "Chase")
	_race_again.visible = status == Status.RESULTS
	_race_again.text = action
	_pause_ghost.visible = status == Status.PAUSE and not training
	_pause_hints.hide()
	_practise.hide()
	_prompt_panel.hide()


## Medal targets for the selected course and truck, the medal for a finished run (-1 before
## the finish), each course's best medal, the tally of best medals as gold, silver, bronze, and
## the best medal of each truck that fits the course, with the one in use.
func show_medals(targets: Array, run_medal: int, course_medals: Dictionary, tally: Array[int], slots: int,
		truck_medals := {}, current := -1) -> void:
	var trial := targets.size() == 3
	_medal_targets.visible = trial and _status == Status.DISPATCH
	_medal_result.visible = trial and _status == Status.RESULTS and run_medal >= 0
	if trial:
		for index: int in 3:
			_target_times[index].text = "%.1f s" % targets[index]
	if _medal_result.visible:
		_result_badge.visible = run_medal > MedalArt.NONE
		_result_badge.texture = MedalArt.texture(run_medal)
		_result_text.text = MedalArt.NAMES[run_medal]
		if run_medal < MedalArt.GOLD:
			var next := run_medal + 1
			_result_text.text += "  ·  %s %.1f s" % [MedalArt.NAMES[next], targets[MedalArt.GOLD - next]]
	for index: int in course_medals:
		var medal: int = course_medals[index]
		_course_buttons[index].icon = MedalArt.texture(medal) if medal > MedalArt.NONE else null
	_trial_trucks.visible = _trial_jobs.visible and not truck_medals.is_empty()
	for profile: int in _truck_buttons:
		var button := _truck_buttons[profile]
		button.visible = truck_medals.has(profile)
		var medal: int = truck_medals.get(profile, MedalArt.NONE)
		button.icon = MedalArt.texture(medal) if medal > MedalArt.NONE else null
		button.set_pressed_no_signal(profile == current)
	for index: int in 3:
		_tally_counts[index].text = str(tally[index])
	_tally_total.text = "of %d" % slots


func show_ghost(enabled: bool) -> void:
	_ghost.text = "Ghost on" if enabled else "Ghost off"
	_pause_ghost.text = _ghost.text


func show_shift(remaining: float, objective: String, delivered: int, total: int,
		status: Status, cab: bool, invoice: Dictionary, contract: Dictionary, earned := -1,
		incident := "", missing_freight := false) -> void:
	if status != _status:
		_move_details(status)
		if status != Status.DISPATCH and _office.visible:
			_office.hide()
			_career_page = CareerPage.LOBBY
			_update_margins()
		_status = status
	_dispatch_panel.visible = status == Status.DISPATCH
	_race_header.visible = status == Status.ACTIVE
	_modal.visible = status == Status.PAUSE or status == Status.RESULTS
	_objective.text = objective
	var graded := Economy.graded(contract)
	var orientation: bool = contract.get("orientation", false)
	_invoice_stars.visible = status == Status.RESULTS and invoice.has("stars")
	if not orientation or status != Status.ACTIVE:
		_prompt_panel.hide()
	_medal_targets.hide()
	_medal_result.hide()
	_pause_ghost.hide()
	match status:
		Status.DISPATCH:
			_select_tab(PAID_SHIFT)
			_truck.hide()
			_action.show()
			_objective.show()
			_clock.show()
			_action.text = "Start shift"
			if graded:
				_clock.text = "%d pallets · %s · target %s · $%d per accepted load\n3 stars pay $%d · $%d per write-off" % [
					total, _minutes(contract.deadline), _short_time(contract.target), contract.rate,
					contract.grade_bonus[3], contract.loss]
			else:
				_clock.text = "%d pallets · %s · $%d per accepted load\nClean finish $%d/min up to $%d · $%d per write-off" % [
					total, _minutes(contract.deadline), contract.rate, contract.bonus_rate, contract.bonus_cap, contract.loss]
		Status.ACTIVE, Status.PAUSE when orientation:
			_clock.text = "Untimed"
		Status.RESULTS when orientation:
			_objective.text = "Orientation invoice"
			_clock.text = "%s\nFlat pay  %s\nNet pay  %s" % [invoice.reason, _money(invoice.labour), _money(invoice.net)]
		Status.ACTIVE, Status.PAUSE:
			var timing := _short_time(ceili(remaining)) + " left"
			if graded:
				var target_left := remaining - (float(contract.deadline) - float(contract.target))
				if missing_freight:
					timing += "\nWrite-off · no stars"
				elif incident.is_empty() and target_left > 0.0:
					var target := "3★ in " + _short_time(ceili(target_left))
					timing = target if status == Status.ACTIVE else timing + " · " + target
				elif not incident.is_empty():
					timing += "\n" + incident + " · 1★ max"
			_clock.text = "%d / %d delivered · %s" % [delivered, total, timing]
			if earned >= 0:
				_clock.text += " · %s earned" % _money(earned)
		Status.RESULTS:
			_objective.text = "Shift invoice"
			if invoice.has("day"):
				_objective.text = "Day %d invoice · %s" % [invoice.day, invoice.customer]
			# The invoice's own counts, so a reopened invoice and a rush load read the same as at the end of the shift.
			delivered = int(invoice.get("delivered", delivered))
			total = int(invoice.get("total", total))
			var lines := PackedStringArray(["%s · %d / %d delivered" % [invoice.reason, delivered, total]])
			if invoice.has("best_move"):
				lines.append(invoice.best_move)
			if invoice.has("stars"):
				_invoice_stars.stars = invoice.stars
				if invoice.stars == 1 and invoice.has("incident"):
					lines.append(invoice.incident + " · 1 star")
				elif invoice.stars == 2:
					lines.append("Clean finish · over target")
				lines.append("Time  %s    Target  %s" % [_short_time(invoice.time), _short_time(invoice.target)])
				lines.append("Labour  %s    Grade bonus  %s" % [_money(invoice.labour), _money(invoice.bonus)])
			else:
				lines.append("Labour  %s    Time bonus  %s" % [_money(invoice.labour), _money(invoice.bonus)])
			if invoice.has("callout"):
				lines.append("Call-out  " + _money(invoice.callout))
				var running := _money(-invoice.running)
				if invoice.get("wear_cost", 0) > 0:
					running += " (wear %s)" % _money(invoice.wear_cost)
				lines.append("Running  %s    Transport  %s" % [running, _money(-invoice.transport)])
				if invoice.rental > 0:
					lines.append("Rental paid at booking  " + _money(-invoice.rental))
			if invoice.has("event_label"):
				var pay := _money(invoice.event_pay)
				if invoice.event_pay < 0:
					pay += " · " + invoice.event_note
				lines.append("%s  %s" % [invoice.event_label, pay if invoice.event_pay != 0 else invoice.event_note])
			if invoice.get("condition_pay", 0) > 0:
				lines.append("%s premium  %s" % [condition_name(contract), _money(invoice.condition_pay)])
			if invoice.get("turn_credit", 0) > 0:
				lines.append("Dock turn credit  " + _money(invoice.turn_credit))
			if invoice.has("crew"):
				var outcome: String = {Holt.WON: "You win", Holt.LOST: "Holt wins", Holt.TIED: "Tied"}.get(invoice.crew, "")
				lines.append("Two crews  You %d · Holt %d · %s" % [delivered, invoice.holt_loads, outcome])
				if invoice.crew_bonus > 0:
					lines.append("Two-crew bonus  " + _money(invoice.crew_bonus))
			if invoice.get("wear", 0) > 0 and invoice.has("truck_condition"):
				lines.append("Truck wear  −%d · now %d%%" % [invoice.wear, invoice.truck_condition])
			if invoice.charges > 0:
				lines.append("Stock charges  " + _money(-invoice.charges))
				lines.append_array(PackedStringArray(invoice.losses))
			lines.append("Net pay  " + _money(invoice.net))
			_clock.text = "\n".join(lines)
	_pause.visible = status == Status.PAUSE
	_pause_music.visible = _music_available and status == Status.PAUSE
	_restart.visible = orientation and status == Status.PAUSE
	_pause_hints.visible = _hints_option and not orientation and status == Status.PAUSE
	_practise.visible = not _practise_lesson.is_empty() and not orientation and status == Status.PAUSE
	if status != Status.PAUSE and not _practise_lesson.is_empty():
		_practise.text = "Practise: " + _practise_lesson
	_clock_out.visible = status == Status.PAUSE
	_camera.visible = status == Status.PAUSE
	_camera.text = "Camera · " + ("Cab" if cab else "Chase")
	_dispatch_exit.visible = status == Status.RESULTS
	_dispatch_exit.text = "Dispatch"
	_race_again.hide()


## "Night", "Rain" or "Night and rain" for the offer's condition, empty for day.
static func condition_name(offer: Dictionary) -> String:
	return {JobBoard.NIGHT: "Night", JobBoard.RAIN: "Rain", JobBoard.NIGHT_RAIN: "Night and rain"}.get(
		JobBoard.condition_of(offer), "")


func show_career(career: Career, contract: Dictionary, status: Status, notice: String, saved: bool) -> void:
	if status == Status.RESULTS:
		if saved:
			_clock.text += "\nCash  " + _money(career.cash())
			var receipt := career.pending_invoice()
			var moved: Array = receipt.get("standing_moved", [])
			if receipt.get("standing_earned", false):
				_clock.text += "\nStanding contract earned · " + str(receipt.customer)
			elif moved.size() == 2 and moved[0] != moved[1]:
				_clock.text += "\n%s standing %s to %d" % [Clients.short_name(receipt.customer),
					"up" if moved[1] > moved[0] else "down", moved[1]]
		if not notice.is_empty():
			_clock.text += "\n" + notice
		_dispatch_exit.text = "Next day" if notice.is_empty() else "Try again"
		return
	if status != Status.DISPATCH:
		return
	_office.show()
	_orientation_offered = career.orientation_pending()
	_job_board.disabled = career.error != OK or _orientation_offered
	if career.error != OK:
		_lobby_summary.text = notice
		_dealer_allowed = false
		_show_dispatch_page()
		return
	var booking := career.accepted()
	var booked: bool = booking == contract.id
	var truck_name: String = Truck.PROFILES[career.truck()].name
	var requirement := Contracts.equipment_requirement(contract, career.truck())
	var quote := career.quote(contract.id, true)
	_action.disabled = not career.can_book(contract.id)
	_action.text = "Start shift"
	if not booked and not _action.disabled and quote.get("rental", 0) > 0:
		_action.text = "Rent & start · " + _money(quote.rental)
	_dealer_allowed = career.can_change_truck()
	_show_messages(career)
	_show_clients(career)
	_show_dispatch_page()
	_lobby_summary.text = "Day %d   ·   Cash %s" % [career.day(), _money(career.cash())]
	if career.wallet_adjustment() != 0:
		_lobby_summary.text += "\nBalance adjusted by " + _money(career.wallet_adjustment())
	_board_summary.text = _lobby_summary.text
	_offer_ids = career.offers()
	var can_pass := career.can_pass_day()
	if can_pass:
		_action.text = "Next day"
		_action.disabled = false
	for slot: int in _contract_buttons.size():
		var offer := _contract_buttons[slot]
		offer.visible = slot < _offer_ids.size()
		if not offer.visible:
			continue
		var available := career.contract_for(_offer_ids[slot])
		var offer_quote := career.quote(available.id, true)
		var pay := "%s   ·   %s" % [_money(offer_quote.get("net", available.rate * available.pickups.size()
			+ int(available.get("callout", 0)))), _minutes(available.deadline)]
		if not career.can_book(available.id):
			pay += " · Locked"
		elif offer_quote.get("rental", 0) > 0:
			pay += " · Rental"
		if available.get("standing", available.id == Contracts.CEDAR_ROUTE.id) or available.get("regular", false):
			pay += " · Regular"
		elif available.get("priority", false):
			pay += " · Priority"
		if JobBoard.condition_of(available) != JobBoard.DAY:
			pay += " · " + condition_name(available)
		if JobBoard.event_pays(available):
			pay += " · Extra work"
		if available.get("two_crew", false):
			pay += " · Two crews"
		elif available.get("holt_quote", false):
			pay += " · Holt quoting"
		if available.id == booking:
			pay += " · Booked"
		_set_board_offer(offer, available.name, pay, available.id == contract.id)
	_site_plan.show_site(contract)
	var total: int = contract.pickups.size()
	_job_title.text = contract.name
	_job_customer.text = str(contract.customer) if contract.customer == contract.site else "%s   ·   %s" % [contract.customer, contract.site]
	_job_standing.level = career.standing(contract.customer)
	_job_standing.tooltip_text = "Standing %d of %d" % [_job_standing.level, Clients.TOP]
	_job_standing.accessibility_name = _job_standing.tooltip_text
	var regular: bool = contract.get("standing", false) or contract.get("regular", false)
	_job_priority.visible = regular or contract.get("priority", false)
	_job_priority.text = "Regular" if regular else "Priority"
	_job_event.visible = JobBoard.event_pays(contract)
	_job_condition.visible = JobBoard.condition_of(contract) != JobBoard.DAY
	_condition_icon.night = JobBoard.is_night(contract)
	_condition_icon.rain = JobBoard.is_rain(contract)
	_condition_text.text = "%s shift · %s premium" % [condition_name(contract), _money(contract.get("condition_pay", 0))]
	_job_holt.visible = contract.get("two_crew", false) or contract.get("holt_quote", false)
	_job_holt.text = "Two crews · Holt Lifting works the same site" if contract.get("two_crew", false) \
		else "Holt Lifting is also quoting"
	var units := "containers" if contract.get("cargo_kind") == "container" else "loads"
	_job_load.text = "%d %s   ·   %s   ·   %d kg/load   ·   %s" % [
		total, units, contract.freight, roundi(contract.mass), _minutes(contract.deadline)]
	if contract.has("load_centre"):
		_job_load.text += "   ·   %.2f m load centre" % contract.load_centre
	if not quote.is_empty():
		_job_pay.text = "%s net before bonus" % _money(quote.net)
		_career_note.text = "%s\n%s call-out · %s/load\n%s running" % [
			Truck.PROFILES[quote.truck].name, _money(contract.callout), _money(contract.rate), _money(quote.running)]
		if quote.transport > 0:
			_career_note.text += " · %s transport" % _money(quote.transport)
		if quote.rental > 0:
			_career_note.text += " · %s rental" % _money(quote.rental)
		var condition := career.condition(quote.truck) if quote.rental == 0 else 100
		if condition < Economy.WEAR_FLOOR:
			_career_note.text += "\n%s at %d%%: lift slower, costs more to run" % [FLEET_NAMES[quote.truck], condition]
	else:
		var gross: int = total * contract.rate + int(contract.get("callout", 0))
		_job_pay.text = "%s gross" % _money(gross)
		_career_note.text = "%s · %s/load" % [truck_name, _money(contract.rate)]
	if Economy.graded(contract):
		_career_note.text += "\nTarget %s · 3 stars pay %s" % [_short_time(contract.target), _money(contract.grade_bonus[3])]
	else:
		_career_note.text += "\nClean bonus up to " + _money(contract.bonus_cap)
	if contract.get("two_crew", false):
		_career_note.text += "\nMore loads than Holt pays %s" % _money(contract.get("crew_bonus", 0))
	_career_note.text += "\n%s/write-off · %s max charge" % [_money(contract.loss), _money(contract.loss * total)]
	var record: Dictionary = career.best(contract) if Economy.graded(contract) else {}
	_job_best.visible = not record.is_empty()
	if _job_best.visible:
		_job_best_stars.stars = record.stars
		_job_best_text.text = "Best: %d %s" % [record.stars, "star" if record.stars == 1 else "stars"]
		if record.has("time"):
			_job_best_text.text += ", " + _short_time(record.time)
	if contract.get("dock_check_in", false) and quote.get("truck", career.truck()) == Truck.STAND_UP:
		_career_note.text += "\n%s clean dock credit" % _money(90 if not quote.is_empty() else Contracts.DOCK_TURN_CREDIT)
	_job_brief.text = career.customer_note(contract)
	var warnings := PackedStringArray()
	if can_pass:
		warnings.append("No new shifts for your fleet.")
	elif not career.can_book(contract.id) and not requirement.is_empty():
		warnings.append("Requires " + requirement.left(1).to_lower() + requirement.substr(1) + ".")
		var rental: int = quote.get("rental", 0)
		if rental > 0:
			warnings.append("%s cash needed to rent." % _money(rental))
	if booked:
		warnings.append("Your booked shift starts from the beginning.")
	elif not booking.is_empty() and not _action.disabled:
		warnings.append("Starting this job replaces your booking.")
		var paid_rental: int = career.quote(booking).get("rental", 0)
		if paid_rental > 0:
			warnings.append("%s already paid for the original rental." % _money(paid_rental))
	if not notice.is_empty():
		warnings.append(notice)
	_job_warning.text = "\n".join(warnings)
	_job_warning.visible = not warnings.is_empty()
	var owns_compact := career.owns(Truck.COMPACT)
	_dealer_note.text = "Dealer · %s in use\nCompact · 700 kg · Side shift and adjustable fork spacing" % truck_name
	if not owns_compact:
		_dealer_note.text += "\nMini Electric trade-in credit · " + _money(Career.MINI_TRADE)
	if not notice.is_empty():
		_dealer_note.text += "\n" + notice
	_buy.visible = not owns_compact
	_buy.disabled = career.cash() < Career.COMPACT_PRICE
	_trade.visible = not owns_compact and career.owns(Truck.STARTER)
	_trade.disabled = career.cash() < Career.COMPACT_PRICE - Career.MINI_TRADE
	var owns_counterbalance := career.owns(Truck.COUNTERBALANCE)
	_counterbalance_offer.visible = career.day() >= Economy.dealer_day(Truck.COUNTERBALANCE) and not owns_counterbalance
	_buy_counterbalance.disabled = career.cash() < Career.COUNTERBALANCE_PRICE
	var owns_reach := career.owns(Truck.REACH)
	_reach_offer.visible = career.day() >= Economy.dealer_day(Truck.REACH) and not owns_reach
	_buy_reach.disabled = career.cash() < Career.REACH_PRICE
	var owns_pneumatic := career.owns(Truck.PNEUMATIC)
	_pneumatic_offer.visible = career.day() >= Economy.dealer_day(Truck.PNEUMATIC) and not owns_pneumatic
	_buy_pneumatic.disabled = career.cash() < Career.PNEUMATIC_PRICE
	var offer_count := int(not owns_compact) + int(_counterbalance_offer.visible) + int(_reach_offer.visible) \
		+ int(_pneumatic_offer.visible)
	for profile: int in _specialist_offers:
		_update_specialist_offer(career, profile)
		offer_count += int(_specialist_offers[profile].visible)
	_dealer_scroll.visible = offer_count > 0
	_dealer_scroll.custom_minimum_size.y = minf(210.0, offer_count * 45.0 \
		+ maxi(0, offer_count - 1) * _dealer_offers.get_theme_constant("separation"))
	var fleet_count := 0
	for profile: int in _fleet_buttons:
		if career.owns(profile):
			fleet_count += 1
	for profile: int in _fleet_buttons:
		var truck_button := _fleet_buttons[profile]
		truck_button.visible = career.owns(profile) and (fleet_count > 1 or profile != Truck.STARTER)
		truck_button.disabled = career.truck() == profile
	_show_upgrades(career)


func _choose_offer(slot: int) -> void:
	if slot < _offer_ids.size():
		contract_selected.emit(_offer_ids[slot])


func _money(amount: int) -> String:
	return Economy.money(amount)


func _select_tab(index: int) -> void:
	var training := index in LESSON_INDICES
	var trial := not training and index != PAID_SHIFT
	_contracts.set_pressed_no_signal(index == PAID_SHIFT)
	_practice.set_pressed_no_signal(training)
	_trials.set_pressed_no_signal(trial)
	_trial_jobs.visible = trial
	_site_jobs.visible = trial
	_trial_extras.visible = trial
	if not trial:
		_trial_trucks.hide()
	for course: int in _course_buttons:
		_course_buttons[course].set_pressed_no_signal(index == course)
	_lessons.visible = training
	for lesson: int in _lesson_buttons.size():
		_lesson_buttons[lesson].set_pressed_no_signal(index == LESSON_INDICES[lesson])


func show_sound(enabled: bool) -> void:
	_sound.text = "Effects on" if enabled else "Effects off"


func show_music(available: bool, enabled: bool) -> void:
	_music_available = available
	_music.visible = available and not _dispatch_mode_locked
	_pause_music.visible = available and _status == Status.PAUSE
	_music.text = "Music on" if enabled else "Music off"
	_pause_music.text = _music.text


func use_main_menu() -> void:
	_dispatch_mode_locked = true
	_dispatch.hide()
	_sound.hide()
	_music.hide()
	_main_menu.show()


static func mode_for_job(index: int) -> int:
	if index == PAID_SHIFT:
		return PAID_SHIFT
	return FIRST_LESSON if index in LESSON_INDICES else 0


func _move_details(status: Status) -> void:
	var target := _modal_details
	if status == Status.DISPATCH:
		target = _dispatch_details
	elif status == Status.ACTIVE:
		target = _race_details
	_objective.reparent(target, false)
	_clock.reparent(target, false)
	if target == _modal_details:
		_modal_details.move_child(_objective, 0)
		_modal_details.move_child(_invoice_stars, 1)
		_modal_details.move_child(_medal_result, 2)
	var alignment := HORIZONTAL_ALIGNMENT_LEFT if status == Status.ACTIVE else HORIZONTAL_ALIGNMENT_CENTER
	_objective.horizontal_alignment = alignment
	_objective.show()
	_clock.horizontal_alignment = alignment
	_objective.add_theme_font_size_override("font_size", 17)
	_clock.show()


func _panel(parent: Control, colour: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _panel_style(colour))
	parent.add_child(panel)
	return panel


func _panel_style(colour: Color) -> StyleBoxFlat:
	var background := StyleBoxFlat.new()
	background.bg_color = colour
	background.set_corner_radius_all(9)
	background.content_margin_left = 9
	background.content_margin_right = 9
	background.content_margin_top = 6
	background.content_margin_bottom = 7
	return background


func _column(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(column)
	return column


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	return row


func _medal_row(parent: Control) -> HBoxContainer:
	var row := _row(parent)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	return row


func _medal_label(parent: Control, font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_color_override("font_color", TEXT_COLOUR)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _button(parent: Control, caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 45
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	return button


func _job_button(parent: Control, caption: String, group: ButtonGroup, index: int) -> Button:
	var button := _button(parent, caption)
	button.toggle_mode = true
	button.button_group = group
	button.pressed.connect(func() -> void: job_selected.emit(index))
	return button


## Shift length on the cards, as "9 min" or "9:30 min".
func _minutes(seconds: float) -> String:
	var whole := roundi(seconds)
	return "%d min" % (whole / 60) if whole % 60 == 0 else "%s min" % _short_time(whole)


func _short_time(seconds: float) -> String:
	var whole := floori(seconds)
	return "%d:%02d" % [whole / 60, whole % 60]


func _format_time(seconds: float) -> String:
	var hundredths := floori(seconds * 100.0)
	return "%02d:%02d.%02d" % [hundredths / 6000, (hundredths / 100) % 60, hundredths % 100]


func show_story(order: Dictionary, status: Status) -> void:
	var sandbox: bool = order.get("sandbox", false)
	_tow.visible = status == Status.PAUSE and not sandbox and not order.has("challenge")
	_leave_booked.visible = _tow.visible
	if _leave_booked.visible:
		_pause_music.hide()
		_camera.hide()
		_practise.visible = not _practise_lesson.is_empty()
		if _practise.visible:
			_practise.text = "Practise " + _practise_lesson
	var opening: bool = order.get("mission") == 1 and not order.get("extra", false) and not order.get("replay", false)
	_restart.visible = status == Status.PAUSE
	if sandbox:
		_objective.text = order.name
		_clock.text = ""
		_clock_out.text = "Leave yard"
	elif opening:
		_clock.text = "Untimed"
		_clock_out.text = "Skip introduction"
	if status == Status.PAUSE:
		_objective.text = order.name


var _bay_label := ""
var _bay_anchor := Vector2.ZERO
var _bay_direction := Vector2.DOWN


func clear_bay() -> void:
	if not _bay_label.is_empty():
		_bay_label = ""
		queue_redraw()


func point_to_bay(camera: Camera3D, bay: Vector3, number: String, distance: float, lift_left: float) -> void:
	_bay_label = "BAY " + number
	if distance >= 0.0:
		_bay_label += "   %.1f m" % distance
	var local := camera.to_local(bay)
	var margin := 94.0
	var right := maxf(size.x * 0.5, lift_left - margin)
	_bay_direction = Vector2.DOWN
	if local.z >= -camera.near:
		_bay_direction = Vector2.DOWN if absf(local.x) < 0.5 else Vector2(signf(local.x), 0)
		_bay_anchor = Vector2(clampf(size.x * 0.5 + size.x * _bay_direction.x, margin, right), size.y * 0.45)
	else:
		var point := camera.unproject_position(bay)
		_bay_anchor = Vector2(clampf(point.x, margin, right), clampf(point.y - 60, 94, size.y * 0.45))
		if point.x < margin or point.x > right:
			_bay_direction = Vector2(signf(point.x - size.x * 0.5), 0)
	queue_redraw()


func _draw() -> void:
	if _bay_label.is_empty():
		return
	var font := get_theme_default_font()
	var width := font.get_string_size(_bay_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 22
	var rect := Rect2(_bay_anchor - Vector2(width * 0.5, 16), Vector2(width, 32))
	var ink := Color("172640")
	var yellow := Color("ffcf39")
	var base := _bay_anchor + _bay_direction * rect.size * 0.5
	var side := _bay_direction.orthogonal() * 11
	var arrow := PackedVector2Array([base - side, base + _bay_direction * 14, base + side])
	draw_rect(rect.grow(2), ink)
	draw_polyline(arrow, ink, 5, true)
	draw_colored_polygon(arrow, yellow)
	draw_rect(rect, yellow)
	draw_string(font, rect.position + Vector2(0, 22), _bay_label, HORIZONTAL_ALIGNMENT_CENTER, width, 17, ink)
