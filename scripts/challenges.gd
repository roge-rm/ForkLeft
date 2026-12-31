extends Control

const Campaign := preload("res://scripts/campaign.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Truck := preload("res://scripts/truck.gd")
const Ghost := preload("res://scripts/trial_ghost.gd")
const Kit := preload("res://art/kit/service_kit.gd")
const CourseMap := preload("res://scripts/contract_map.gd")
const SAVE := "user://yard_records.cfg"
const RUNS := "user://challenge_ghosts"
const VERSION := 1
# Each course has a stable key, worksite layout and provisional medal times in seconds.
const COURSES := [
	["reverse", "Cedar reverse approach", 2, "Back the loaded truck at least 3 m. Set down in 14.", [38, 55, 85]],
	["glass", "Glass precision", 20, "Centre the glass within 15 cm. Avoid hard contact.", [55, 82, 120]],
	["clearance", "Industrial clearance", 35, "Clear the machine skid without a knock or drop.", [70, 105, 150]],
	["holt", "Holt rematch", 10, "Beat Wes on clean deliveries. Time breaks a tie.", [85, 120, 160]],
	["stack", "Stacking", 7, "Raise the pallet onto the stand. Back out level.", []],
	["swing", "Rear swing", 2, "Turn through 90° and deliver without a bump.", []],
	["brake", "Loaded braking", 6, "Reach 2 m/s with a load, brake to a stop, then deliver.", []],
	["salvage", "Salvage", 9, "Work around the spill and recover the loose freight.", []],
	["centre", "Load centres", 37, "Keep the coil low. Deliver it without a drop.", []],
]

static var last_day := ""
static var last_course := 0
static var last_profile := -1
static var last_result := ""
var _launch: Callable
var _back: Callable
var _handling := {}
var _stats := ConfigFile.new()
var _page: HBoxContainer


class Run extends Node:
	var game: Node
	var ghost: Ghost
	var captured := PackedFloat32Array()
	var next_sample := 0.0
	var reverse := 0.0
	var peak_angle := 0.0
	var initial_heading: Vector3
	var up_to_speed := false
	var braked := false
	var high_speed := false

	func _physics_process(delta: float) -> void:
		if not game.controls.driving_enabled:
			return
		var truck: RigidBody3D = game.truck
		var load: RigidBody3D = game.shift.loads[0]
		var time: float = game.elapsed
		var backward := truck.global_basis.z
		peak_angle = maxf(peak_angle, initial_heading.angle_to(backward))
		if load.tine_contact and load.position.y > 0.07:
			var speed := truck.linear_velocity.length()
			reverse += maxf(0.0, truck.linear_velocity.dot(backward)) * delta
			up_to_speed = up_to_speed or speed >= 2.0
			braked = braked or (up_to_speed and game.controls.brake and speed < 0.08)
			high_speed = high_speed or (load.position.y > 0.60 and speed > 1.0)
		if ghost == null:
			return
		if time >= next_sample:
			next_sample = time + Ghost.INTERVAL
			captured.append_array(Ghost.capture(time, truck, game.mast, load))
		if ghost.has_run():
			ghost.show_at(time)
			ghost.update_visibility(game.ghost_enabled, game.camera_rig.camera, game.camera_rig.in_cab)


static func order(index: int, handling: Dictionary, profile := -1) -> Dictionary:
	var course: Array = COURSES[index]
	var job := Campaign.mission(course[2], handling)
	job.challenge = course[1]
	job.course_index = index
	job.name = course[1]
	job.brief = course[3]
	job.medals = course[4]
	job.deadline = 900.0 if not job.medals.is_empty() else 86400.0
	job.rate = 0
	job.loss = 0
	if index in [0, 5]:
		job.erase("closure")
		job.family = "orientation"
		job.start = Vector3(0, 0.407, 5.6)
		job.pickups = [Vector3(0, 0, 1)]
		job.drops = [Vector3(0, 0, 8.6) if index == 0 else Vector3(-6.6, 0, 7.05)]
		job.numbers = ["14"]
	elif index != 3 and index != 7:
		for field: String in ["pickups", "drops", "numbers"]:
			job[field] = job[field].slice(0, 1)
	if profile >= 0 and profile < Truck.PROFILES.size() and Contracts.equipment_requirement(job, profile).is_empty():
		job.profile = profile
	return job


static func daily(day: String, handling: Dictionary) -> Dictionary:
	var serial := Time.get_unix_time_from_datetime_string(day + "T00:00:00") / 86400
	var job := order(posmod(serial, 4), handling)
	var trucks := []
	for i: int in Truck.PROFILES.size():
		if Contracts.equipment_requirement(job, i).is_empty():
			trucks.append(i)
	job.profile = trucks[posmod(serial / 4, trucks.size())]
	job.condition = "night" if posmod(serial / 4, 2) else "day"
	job.daily = day
	job.name = "Daily · " + str(job.name)
	job.challenge = job.name
	return job


static func key(job: Dictionary) -> String:
	var assist := "assisted" if job.handling.get("assisted", false) else "manual"
	return "v%d_%d_%s_%d_%s_%s" % [VERSION, job.revision, COURSES[job.course_index][0],
		job.profile, job.handling.get("preset", "standard"), assist] + str(job.get("daily", ""))


static func _path(job: Dictionary, directory: String) -> String:
	return directory.path_join(key(job) + ".run")


static func attach(game: Node, job: Dictionary, directory := RUNS) -> void:
	var run := Run.new()
	run.name = "Challenge"
	run.game = game
	run.initial_heading = game.truck.global_basis.z
	game.shift.add_child(run)
	if not job.medals.is_empty():
		run.ghost = Ghost.new()
		run.add_child(run.ghost)
		run.ghost.samples = Ghost.load_run(_path(job, directory))
		if run.ghost.has_run():
			run.ghost.build(game.truck, game.mast, game.shift.loads[0], game._operator_profile)


static func missed(job: Dictionary, run: Run) -> String:
	var shift = run.game.shift
	if not shift.base_complete():
		return "Incomplete"
	match job.course_index:
		0:
			if run.reverse < 3.0:
				return "Reverse at least 3 m"
		1:
			var at: Vector3 = shift.loads[0].position - job.drops[0]
			if Vector2(at.x, at.z).length() > 0.15:
				return "Outside the centre mark"
		3:
			if shift.invoice.get("crew") != "won":
				return "Wes held you off"
		5:
			if run.peak_angle < deg_to_rad(89.0):
				return "Turn a full 90°"
		6:
			if not run.braked:
				return "Stop with Brake after reaching 2 m/s"
		8:
			if run.high_speed:
				return "Lower the load before speeding up"
	if job.course_index in [1, 2, 5] and shift.contacts > 0:
		return "Hard contact"
	if job.course_index in [2, 8] and shift.drops > 0:
		return "Dropped load"
	return ""


static func medal(seconds: float, marks: Array) -> String:
	for i: int in marks.size():
		if seconds <= marks[i]:
			return ["Gold", "Silver", "Bronze"][i]
	return "Finished"


static func record(game: Node, job: Dictionary, path := SAVE, directory := RUNS) -> void:
	var run := game.shift.get_node("Challenge") as Run
	last_day = job.get("daily", "")
	last_course = job.course_index
	last_profile = job.profile
	last_result = missed(job, run)
	if not last_result.is_empty():
		return
	var stats := ConfigFile.new()
	stats.load(path)
	var id := key(job)
	var seconds: float = game.elapsed
	if job.medals.is_empty():
		last_result = "Exercise complete"
		stats.set_value("practice", id, true)
	else:
		last_result = "%s · %.2f s" % [medal(seconds, job.medals), seconds]
		var best := float(stats.get_value("times", id, INF))
		if seconds >= best:
			last_result += " · +%.2f s" % (seconds - best)
			return
		stats.set_value("times", id, seconds)
		last_result += " · Personal best"
	if stats.save(path) != OK:
		last_result = "Could not save the result"
	elif not job.medals.is_empty():
		run.captured.append_array(Ghost.capture(seconds, game.truck, game.mast, game.shift.loads[0]))
		if Ghost.save_run(_path(job, directory), run.captured) != OK:
			last_result += " · Ghost unavailable"


func setup(launch: Callable, back: Callable, handling := {}) -> void:
	_launch = launch
	_back = back
	_handling = handling
	_stats.load(SAVE)
	var shade := ColorRect.new()
	shade.color = Color("101d30f3")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page = HBoxContainer.new()
	add_child(_page)
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page.offset_left = 14
	_page.offset_right = -14
	_page.offset_top = 10
	_page.offset_bottom = -10
	_page.add_theme_constant_override("separation", 18)
	_draw_page()


func _label(parent: Control, title: String, points := 17) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", Kit.IVORY)
	parent.add_child(label)
	return label


func _button(parent: Control, title: String, action: Callable, selected := false) -> void:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 42
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Kit.ENAMEL if selected else Kit.INK
	style.set_corner_radius_all(6)
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_color_override("font_color", Kit.INK_DEEP if selected else Kit.IVORY)
	button.pressed.connect(action)
	parent.add_child(button)


func _draw_page() -> void:
	for child: Node in _page.get_children():
		_page.remove_child(child)
		child.queue_free()
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 258
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_page.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var today := Time.get_date_string_from_system()
	if not last_day.is_empty() and last_day != today:
		last_day = ""
		last_result = ""
	_button(list, "Daily · " + today, func() -> void:
		last_day = today
		last_result = ""
		_draw_page(), last_day == today)
	for i: int in COURSES.size():
		if i == 0 or i == 4:
			_label(list, "Challenges" if i == 0 else "Exercises", 21)
		_button(list, COURSES[i][1], func() -> void:
			last_day = ""
			last_course = i
			last_result = ""
			last_profile = -1
			_draw_page(), i == last_course and last_day.is_empty())
		if i == last_course and last_day.is_empty():
			scroll.ensure_control_visible.call_deferred(list.get_child(-1))
	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_child(detail)
	var job := order(last_course, _handling, last_profile) if last_day.is_empty() else daily(last_day, _handling)
	var title := _label(detail, job.name, 24)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var brief := _label(detail, job.brief, 16)
	brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var map := CourseMap.new()
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map.custom_minimum_size.y = 65
	detail.add_child(map)
	map.show_site(job)
	var trucks := OptionButton.new()
	trucks.custom_minimum_size.y = 42
	trucks.accessibility_name = "Truck"
	for i: int in Truck.PROFILES.size():
		if Contracts.equipment_requirement(job, i).is_empty():
			trucks.add_item(Truck.PROFILES[i].name, i)
	trucks.select(trucks.get_item_index(job.profile))
	trucks.item_selected.connect(func(index: int) -> void:
		last_profile = trucks.get_item_id(index)
		last_result = ""
		_draw_page())
	if not last_day.is_empty():
		trucks.disabled = true
	detail.add_child(trucks)
	var best := float(_stats.get_value("times", key(job), INF))
	if not job.medals.is_empty():
		var next := "Gold"
		var target: float = job.medals[0]
		for i: int in 3:
			if best > job.medals[i]:
				next = ["Gold", "Silver", "Bronze"][i]
				target = job.medals[i]
		var text := "Best %.2f s" % best if is_finite(best) else "No record"
		_label(detail, "%s · %s %.0f s" % [text, next, target])
	elif _stats.get_value("practice", key(job), false):
		_label(detail, "Exercise complete")
	if not last_result.is_empty():
		_label(detail, last_result, 16).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HBoxContainer.new()
	detail.add_child(actions)
	_button(actions, "Back", _back)
	_button(actions, "Retry" if not last_result.is_empty() else "Drive", func() -> void: _launch.call(job), true)
