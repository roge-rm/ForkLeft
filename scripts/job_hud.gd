extends Control

signal job_selected(index: int)
signal contract_selected(id: String)
signal dealer_purchase(trade: bool)
signal dealer_truck_selected(index: int)
signal action_pressed
signal truck_pressed
signal sound_pressed
signal music_pressed
signal pause_pressed
signal camera_pressed
signal dispatch_pressed
signal clock_out_pressed
signal android_back
signal safe_area_changed
signal main_menu_pressed

const Contracts := preload("res://scripts/contracts.gd")
const Career := preload("res://scripts/career.gd")
const Truck := preload("res://scripts/truck.gd")
const ContractMap := preload("res://scripts/contract_map.gd")
const ScreenInsets := preload("res://scripts/screen_insets.gd")
const DISPATCH_ART := preload("res://art/menu/dispatch-office.jpg")
const FIRST_LESSON := 3
const SWITCHBACK := 6
const FORK_FIT := 7
const PAID_SHIFT := 8
const LESSON_INDICES := [FIRST_LESSON, FIRST_LESSON + 1, FIRST_LESSON + 2, FORK_FIT]
const PANEL_COLOUR := Color(0.06, 0.105, 0.145, 0.91)
const MENU_COLOUR := Color(0.06, 0.105, 0.145)
const TEXT_COLOUR := Color(1.0, 0.97, 0.90)
enum Status { DISPATCH, ACTIVE, PAUSE, RESULTS }
enum CareerPage { LOBBY, JOB_BOARD, DEALER }

var _floor: Button
var _raised: Button
var _yard: Button
var _switchback: Button
var _practice: Button
var _contracts: Button
var _trials: Button
var _trial_jobs: HBoxContainer
var _lessons: HBoxContainer
var _lesson_buttons: Array[Button]
var _truck: Button
var _sound: Button
var _music: Button
var _pause_music: Button
var _music_available := false
var _main_menu: Button
var _race_pause: Button
var _pause: Button
var _restart: Button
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
var _career_page := CareerPage.LOBBY
var _office: TextureRect
var _lobby_summary: Label
var _job_board: Button
var _standing_offer: Button
var _standing_progress: Label
var _dealer_panel: VBoxContainer
var _dealer: Button
var _dealer_note: Label
var _buy: Button
var _trade: Button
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
var _status := Status.DISPATCH
var _safe_insets := Vector4.ZERO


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

	_header = MarginContainer.new()
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_header)
	_header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	var top := _column(_header)
	_build_dispatch(top)
	_build_race_header(top)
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
	_lessons = _row(column)
	var lesson_group := ButtonGroup.new()
	for label: String in ["Reverse", "Floor lift", "Shelf lift", "Fork fit"]:
		_lesson_buttons.append(_job_button(_lessons, label, lesson_group,
			LESSON_INDICES[_lesson_buttons.size()]))

	_career_panel = _column(column)
	_career_panel.hide()
	var offers := _row(_career_panel)
	var offer_group := ButtonGroup.new()
	for slot: int in 4:
		var offer := _button(offers, "")
		offer.toggle_mode = true
		offer.button_group = offer_group
		offer.pressed.connect(_choose_offer.bind(slot))
		_contract_buttons.append(offer)
	_standing_offer = _button(_career_panel, "")
	_standing_offer.toggle_mode = true
	_standing_offer.button_group = offer_group
	_standing_offer.pressed.connect(func() -> void: contract_selected.emit(Contracts.CEDAR_ROUTE.id))
	_standing_progress = Label.new()
	_standing_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_standing_progress.add_theme_color_override("font_color", TEXT_COLOUR)
	_standing_progress.add_theme_font_size_override("font_size", 13)
	_career_panel.add_child(_standing_progress)
	var preview := _row(_career_panel)
	_site_plan = ContractMap.new()
	_site_plan.custom_minimum_size = Vector2(126, 122)
	_site_plan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(_site_plan)
	_career_note = Label.new()
	_career_note.add_theme_color_override("font_color", TEXT_COLOUR)
	_career_note.add_theme_font_size_override("font_size", 14)
	_career_note.custom_minimum_size.x = 315
	_career_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_career_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview.add_child(_career_note)
	_build_dealer(column)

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
	_dealer = _button(actions, "Dealer")
	_dealer.hide()
	_dealer.pressed.connect(func() -> void:
		if _dealer_allowed or _career_page == CareerPage.DEALER:
			_career_page = CareerPage.LOBBY if _career_page == CareerPage.DEALER else CareerPage.DEALER
			_show_dispatch_page())
	_main_menu = _button(actions, "Main menu")
	_main_menu.hide()
	_main_menu.pressed.connect(func() -> void: main_menu_pressed.emit())


func _build_dealer(parent: Control) -> void:
	_dealer_panel = _column(parent)
	_dealer_panel.hide()
	_dealer_note = Label.new()
	_dealer_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dealer_note.add_theme_color_override("font_color", TEXT_COLOUR)
	_dealer_note.add_theme_font_size_override("font_size", 14)
	_dealer_panel.add_child(_dealer_note)
	var actions := _row(_dealer_panel)
	_buy = _button(actions, "Buy · $%d" % Career.COMPACT_PRICE)
	_buy.pressed.connect(func() -> void: dealer_purchase.emit(false))
	_trade = _button(actions, "Trade Mini · $%d" % (Career.COMPACT_PRICE - Career.MINI_TRADE))
	_trade.pressed.connect(func() -> void: dealer_purchase.emit(true))
	for profile: int in [Truck.STARTER, Truck.COMPACT]:
		var button := _button(actions, Truck.PROFILES[profile].name)
		button.pressed.connect(func() -> void: dealer_truck_selected.emit(profile))
		_fleet_buttons[profile] = button


func _show_dispatch_page() -> void:
	var lobby := _career_page == CareerPage.LOBBY
	var board := _career_page == CareerPage.JOB_BOARD
	var dealer := _career_page == CareerPage.DEALER
	_career_panel.visible = board
	_dealer_panel.visible = dealer
	_clock.visible = board
	_action.visible = board
	_lobby_summary.visible = lobby
	_job_board.visible = not dealer
	_job_board.text = "Job board" if lobby else "Back to Dispatch"
	_dealer.visible = not board
	_dealer.text = "Back to Dispatch" if dealer else "Dealer"
	_dealer.disabled = not _dealer_allowed and not dealer
	_main_menu.visible = _dispatch_mode_locked and lobby
	_dispatch_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if lobby else Control.SIZE_SHRINK_CENTER
	_dispatch_panel.custom_minimum_size.x = 270 if lobby else 440
	_objective.text = ["Dispatch", "Job board", "Dealer"][_career_page]
	_objective.add_theme_font_size_override("font_size", 37 if lobby else 22)
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if lobby else HORIZONTAL_ALIGNMENT_CENTER
	_update_margins()


func close_dispatch_page() -> bool:
	if _career_page == CareerPage.LOBBY:
		return false
	_career_page = CareerPage.LOBBY
	_show_dispatch_page()
	return true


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
	_race_pause = _button(_race_header, "Ⅱ")
	_race_pause.tooltip_text = "Pause"
	_race_pause.custom_minimum_size.x = 45
	_race_pause.size_flags_horizontal = Control.SIZE_SHRINK_END
	_race_pause.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_race_pause.add_theme_font_size_override("font_size", 21)
	for state: String in ["normal", "hover", "pressed"]:
		var colour := PANEL_COLOUR if state == "normal" else PANEL_COLOUR.lightened(0.18)
		_race_pause.add_theme_stylebox_override(state, _panel_style(colour))
	_race_pause.pressed.connect(func() -> void: pause_pressed.emit())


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
	_pause = _button(column, "Resume")
	_pause.pressed.connect(func() -> void: pause_pressed.emit())
	_restart = _button(column, "Restart")
	_restart.pressed.connect(func() -> void: action_pressed.emit())
	_clock_out = _button(column, "Clock out")
	_clock_out.pressed.connect(func() -> void: clock_out_pressed.emit())
	_camera = _button(column, "Camera · Cab")
	_camera.pressed.connect(func() -> void: camera_pressed.emit())
	_pause_music = _button(column, "Music on")
	_pause_music.hide()
	_pause_music.pressed.connect(func() -> void: music_pressed.emit())
	_race_again = _button(column, "Race again")
	_race_again.pressed.connect(func() -> void: action_pressed.emit())
	_dispatch_exit = _button(column, "Dispatch")
	_dispatch_exit.pressed.connect(func() -> void: dispatch_pressed.emit())
	for button: Button in [_pause, _restart, _clock_out, _camera, _race_again, _dispatch_exit]:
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
	var left := roundi(viewport_size.x * 0.073) if lobby else 12
	var top := roundi(viewport_size.y * 0.31) if lobby else 12
	_header.add_theme_constant_override("margin_left", left + ceili(_safe_insets.x))
	_header.add_theme_constant_override("margin_right", 12 + ceili(_safe_insets.z))
	_header.add_theme_constant_override("margin_top", top + ceili(_safe_insets.y))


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
		_career_panel.hide()
		_dealer.hide()
		_dealer_panel.hide()
		_action.show()
		_action.disabled = false
		_truck.show()
		_truck.disabled = index == FORK_FIT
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


func show_shift(remaining: float, objective: String, delivered: int, total: int,
		status: Status, cab: bool, invoice: Dictionary, contract: Dictionary) -> void:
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
	match status:
		Status.DISPATCH:
			_select_tab(PAID_SHIFT)
			_truck.hide()
			_action.show()
			_action.text = "Start shift"
			_clock.text = "%d pallets · %d min · $%d per accepted load\nClean finish $%d/min up to $%d · $%d per write-off" % [
				total, int(contract.deadline) / 60, contract.rate, contract.bonus_rate, contract.bonus_cap, contract.loss]
		Status.ACTIVE, Status.PAUSE:
			var seconds := ceili(remaining)
			_clock.text = "%d / %d delivered · %d:%02d left" % [delivered, total, seconds / 60, seconds % 60]
		Status.RESULTS:
			_objective.text = "Shift invoice"
			if invoice.has("day"):
				_objective.text = "Day %d invoice · %s" % [invoice.day, invoice.customer]
			var lines := PackedStringArray([
				"%s · %d / %d delivered" % [invoice.reason, delivered, total],
				"Labour  $%d    Time bonus  $%d" % [invoice.labour, invoice.bonus],
			])
			if invoice.charges > 0:
				lines.append("Stock charges  −$%d" % invoice.charges)
				lines.append_array(PackedStringArray(invoice.losses))
			lines.append("Net pay  " + _money(invoice.net))
			_clock.text = "\n".join(lines)
	_pause.visible = status == Status.PAUSE
	_pause_music.visible = _music_available and status == Status.PAUSE
	_restart.hide()
	_clock_out.visible = status == Status.PAUSE
	_camera.visible = status == Status.PAUSE
	_camera.text = "Camera · " + ("Cab" if cab else "Chase")
	_dispatch_exit.visible = status == Status.RESULTS
	_dispatch_exit.text = "Dispatch"
	_race_again.hide()


func show_career(career: Career, contract: Dictionary, status: Status, notice: String, saved: bool) -> void:
	if status == Status.RESULTS:
		if saved:
			_clock.text += "\nCash  " + _money(career.cash())
			if career.pending_invoice().get("standing_earned", false):
				_clock.text += "\nStanding contract earned · Cedar Wholesale"
		if not notice.is_empty():
			_clock.text += "\n" + notice
		_dispatch_exit.text = "Next day" if notice.is_empty() else "Try again"
		return
	if status != Status.DISPATCH:
		return
	_office.show()
	_job_board.disabled = career.error != OK
	if career.error != OK:
		_lobby_summary.text = notice
		_dealer_allowed = false
		_show_dispatch_page()
		return
	var accepted := not career.accepted().is_empty()
	var truck_name: String = Truck.PROFILES[career.truck()].name
	var requirement := Contracts.equipment_requirement(contract, career.truck())
	_action.disabled = not requirement.is_empty()
	_dealer_allowed = career.can_change_truck()
	_show_dispatch_page()
	_lobby_summary.text = "Day %d   ·   Cash %s" % [career.day(), _money(career.cash())]
	_clock.text = "%s · %s" % [contract.name, contract.customer]
	_action.text = "Restart shift" if accepted else "Start shift"
	_offer_ids = career.offers()
	var standing := Contracts.CEDAR_ROUTE.id in _offer_ids
	_standing_offer.visible = standing
	_standing_offer.disabled = accepted
	_standing_offer.text = "Standing contract · %s · $%d labour" % [
		Contracts.CEDAR_ROUTE.name, Contracts.CEDAR_ROUTE.rate * Contracts.CEDAR_ROUTE.pickups.size()]
	_standing_offer.set_pressed_no_signal(standing and contract.id == Contracts.CEDAR_ROUTE.id)
	_standing_progress.visible = not standing
	_standing_progress.text = "Cedar standing contract · %d / %d clean Cedar shifts" % [
		career.cedar_progress(), Career.CEDAR_CLEAN_SHIFTS]
	for slot: int in _contract_buttons.size():
		var offer := _contract_buttons[slot]
		offer.visible = slot < _offer_ids.size() and _offer_ids[slot] != Contracts.CEDAR_ROUTE.id
		if not offer.visible:
			continue
		var available: Dictionary = Contracts.BOOK[_offer_ids[slot]]
		var pay := "$%d labour" % (available.rate * available.pickups.size())
		if not Contracts.equipment_requirement(available, career.truck()).is_empty():
			pay += " · Locked"
		offer.text = available.name + "\n" + pay
		offer.disabled = accepted
		offer.set_pressed_no_signal(available.id == contract.id)
	_site_plan.show_site(contract)
	var total: int = contract.pickups.size()
	var conditions := "%s · %s · %d kg/load\n%d pallets · %d min · $%d/load · %s\nClean bonus $%d/min, up to $%d\n$%d/write-off · $%d max charge" % [
		contract.site, contract.freight, roundi(contract.mass), total, int(contract.deadline) / 60,
		contract.rate, truck_name, contract.bonus_rate, contract.bonus_cap, contract.loss, total * contract.loss]
	_career_note.text = conditions + "\n" + career.customer_note(contract)
	if not requirement.is_empty():
		_career_note.text += "\nRequires " + requirement.to_lower() + "."
	if accepted:
		_career_note.text += "\nThis contract restarts from the beginning."
	if not notice.is_empty():
		_career_note.text += "\n" + notice
	var owns_compact := career.owns(Truck.COMPACT)
	_dealer_note.text = "Dealer · %s in use\nCompact · 700 kg · Side shift and adjustable fork spacing" % truck_name
	if not owns_compact:
		_dealer_note.text += "\nMini Electric trade-in credit · $%d" % Career.MINI_TRADE
	if not notice.is_empty():
		_dealer_note.text += "\n" + notice
	_buy.visible = not owns_compact
	_buy.disabled = career.cash() < Career.COMPACT_PRICE
	_trade.visible = not owns_compact and career.owns(Truck.STARTER)
	_trade.disabled = career.cash() < Career.COMPACT_PRICE - Career.MINI_TRADE
	for profile: int in _fleet_buttons:
		var truck_button := _fleet_buttons[profile]
		truck_button.visible = owns_compact and career.owns(profile)
		truck_button.disabled = career.truck() == profile


func _choose_offer(slot: int) -> void:
	if slot < _offer_ids.size():
		contract_selected.emit(_offer_ids[slot])


func _money(amount: int) -> String:
	return "%s$%d" % ["−" if amount < 0 else "", absi(amount)]


func _select_tab(index: int) -> void:
	var training := index in LESSON_INDICES
	var trial := not training and index != PAID_SHIFT
	_contracts.set_pressed_no_signal(index == PAID_SHIFT)
	_practice.set_pressed_no_signal(training)
	_trials.set_pressed_no_signal(trial)
	_trial_jobs.visible = trial
	_floor.set_pressed_no_signal(index == 0)
	_raised.set_pressed_no_signal(index == 1)
	_yard.set_pressed_no_signal(index == 2)
	_switchback.set_pressed_no_signal(index == SWITCHBACK)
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
	var alignment := HORIZONTAL_ALIGNMENT_LEFT if status == Status.ACTIVE else HORIZONTAL_ALIGNMENT_CENTER
	_objective.horizontal_alignment = alignment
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


func _format_time(seconds: float) -> String:
	var hundredths := floori(seconds * 100.0)
	return "%02d:%02d.%02d" % [hundredths / 6000, (hundredths / 100) % 60, hundredths % 100]
