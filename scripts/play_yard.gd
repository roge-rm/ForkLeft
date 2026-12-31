extends Control

## Free drive uses ordinary freight layouts. The building grid is a separate fenced lot.
const Campaign := preload("res://scripts/campaign.gd")
const ContractMap := preload("res://scripts/contract_map.gd")
const Board := preload("res://scripts/job_board.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Truck := preload("res://scripts/truck.gd")
const Props := preload("res://scripts/scenery_props.gd")
const Kit := preload("res://art/kit/service_kit.gd")
const Safe := preload("res://scripts/screen_insets.gd")
const SITES := [46, 6, 12, 5, 13, 23, 17, 27, 20, 40, 36, 37]
const MODES := ["Free drive", "Build yard", "Demolition"]
const STOCK := ["Pallet", "Carton", "Barrel", "Ramp", "Rack", "Cone", "Tower", "Domino"]
const SYMBOLS := ["▥", "□", "●", "▲", "H", "△", "▤", "▮"]
const TEMPLATES := ["Domino aisle", "Unstable towers", "Clear the floor"]
const TOOLS := ["Place", "Rotate", "Copy", "Remove"]
const COST := [2, 1, 1, 1, 1, 1, 4, 3]
const LIMIT := 54
const COLUMNS := 10
const CELLS := 60
const ORIGIN := Vector3(-58, 0, 0)
const GRID_STEP := 2.1
const HOME := 55

var save_path := "user://play_yard.cfg"
var _launch: Callable
var _back: Callable
var _content: VBoxContainer
var _mode := 0
var _site := 0
var _profile := Truck.STARTER
var _condition := Board.DAY
var _mass := 0
var _stock := 0
var _tool := 0
var _template := 0
var _turn := 0
var _shelf := 1
const HEIGHTS := [0.55, 0.95, 1.35]
var _layout := {}
var _slot := 0
var _slots := {}
var _editing := false
var _message := ""
var _favourite := {}
var _preview: Dictionary


func setup(launch: Callable, back: Callable, current := {}) -> void:
	_launch = launch
	_back = back
	var config := ConfigFile.new()
	if config.load(save_path) == OK:
		_restore(config.get_value("yard", "selection", {}))
		var fav: Variant = config.get_value("yard", "favourite", {})
		if fav is Dictionary:
			_favourite = fav
		_slot = clampi(int(config.get_value("yard", "slot", 0)), 0, 2)
		for i: int in 3:
			var entry: Variant = config.get_value("layouts", str(i), false)
			if entry is Dictionary:
				_slots[i] = entry
	if not current.is_empty():
		_editing = true
		_mode = 1
		_profile = current.profile
		_layout = valid_grid(current.grid)
		_shelf = maxi(0, HEIGHTS.find(current.shelf))
	var shade := ColorRect.new()
	shade.color = Color("101d30ed")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var safe := Safe.get_insets(get_viewport_rect().size)
	margin.add_theme_constant_override("margin_left", 16 + ceili(safe.x))
	margin.add_theme_constant_override("margin_top", 8 + ceili(safe.y))
	margin.add_theme_constant_override("margin_right", 16 + ceili(safe.z))
	margin.add_theme_constant_override("margin_bottom", 8 + ceili(safe.w))
	_content = VBoxContainer.new()
	margin.add_child(_content)
	_show_page()


func _selection() -> Dictionary:
	return {"mode": _mode, "site": _site, "truck": _profile, "weather": _condition,
		"shelf": _shelf, "mass": _mass, "template": _template, "grid": _layout.duplicate(true)}


func _restore(values: Variant) -> void:
	if not values is Dictionary:
		return
	_mode = clampi(int(values.get("mode", 0)), 0, MODES.size() - 1)
	_site = clampi(int(values.get("site", 0)), 0, SITES.size() - 1)
	_profile = clampi(int(values.get("truck", 0)), 0, Truck.PROFILES.size() - 1)
	_shelf = clampi(int(values.get("shelf", 1)), 0, HEIGHTS.size() - 1)
	_mass = clampi(int(values.get("mass", 0)), 0, 2)
	_condition = str(values.get("weather", Board.DAY))
	_template = clampi(int(values.get("template", 0)), 0, TEMPLATES.size() - 1)
	_layout = valid_grid(values.get("grid", {}))


func _save() -> bool:
	var config := ConfigFile.new()
	config.set_value("yard", "selection", _selection())
	config.set_value("yard", "favourite", _favourite)
	config.set_value("yard", "slot", _slot)
	for i: int in _slots:
		config.set_value("layouts", str(i), _slots[i])
	return config.save(save_path) == OK


func _button(parent: Control, title: String, action: Callable, active := false) -> Button:
	var button := Button.new()
	button.text = title
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 40
	button.add_theme_font_size_override("font_size", 16)
	var style := StyleBoxFlat.new()
	style.bg_color = Kit.ENAMEL if active else Kit.INK
	style.set_corner_radius_all(6)
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_color_override("font_color", Kit.INK_DEEP if active else Kit.IVORY)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	return row


func _label(parent: Control, title: String, points := 17) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", Kit.IVORY)
	parent.add_child(label)
	return label


func _choice(parent: Control, title: String, items: Array, indices: Array, current: Variant, action: Callable) -> void:
	var line := _row(parent)
	_label(line, title).custom_minimum_size.x = 104
	var choice := OptionButton.new()
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice.custom_minimum_size.y = 42
	choice.accessibility_name = title
	for item: String in items:
		choice.add_item(item)
	choice.select(indices.find(current))
	choice.item_selected.connect(func(i: int) -> void:
		action.call(indices[i])
		_show_page())
	line.add_child(choice)


func _show_page() -> void:
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	var nav := _row(_content)
	if _editing:
		_label(nav, "Edit yard · paused", 23)
	for i: int in (0 if _editing else MODES.size()):
		_button(nav, MODES[i], func() -> void:
			_mode = i
			_show_page(), _mode == i)
	var scroller := ScrollContainer.new()
	scroller.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_child(scroller)
	var body := _row(scroller)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 324 if _mode == 0 else 260
	body.add_child(left)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	_preview = Campaign.mission(SITES[_site] if _mode == 0 else 1)
	if _mode == 0:
		_free_setup(left, right)
	else:
		_grid_setup(left, right)
	if not _message.is_empty():
		_label(_content, _message)
		_message = ""
	var footer := _row(_content)
	_button(footer, "Cancel" if _editing else "Back", _back)
	if _mode == 1:
		var slot := OptionButton.new()
		for i: int in 3:
			slot.add_item("Layout %d" % (i + 1) + ("" if _slots.has(i) else " · Empty"))
		slot.select(_slot)
		slot.item_selected.connect(func(i: int) -> void:
			_slot = i
			_show_page())
		footer.add_child(slot)
		_button(footer, "Replace" if _slots.has(_slot) else "Save", _store_layout)
		_button(footer, "Load", _load_layout).disabled = not _slots.has(_slot)
		_button(footer, "Apply and restart" if _editing else "Drive", _start, true)
		return
	_button(footer, "Save favourite", func() -> void:
		_favourite = _selection()
		_message = "Favourite saved" if _save() else "Could not save"
		_show_page())
	var recall := _button(footer, "Load favourite", func() -> void:
		_restore(_favourite)
		_show_page())
	recall.disabled = _favourite.is_empty()
	_button(footer, "Drive", _start, true)


func _store_layout() -> void:
	_slots[_slot] = _selection()
	_message = "Layout %d saved" % (_slot + 1) if _save() else "Could not save the layout"
	_show_page()


func _load_layout() -> void:
	if _slots.has(_slot):
		_restore(_slots[_slot])
		_mode = 1
		_show_page()


func _trucks(parent: Control) -> void:
	var available := []
	var labels := []
	for i: int in Truck.PROFILES.size():
		if Contracts.equipment_requirement(_preview, i).is_empty():
			available.append(i)
			labels.append(Truck.PROFILES[i].name)
	if _profile not in available:
		_profile = _preview.profile
	_choice(parent, "Truck", labels, available, _profile, func(i: int) -> void: _profile = i)


func _free_setup(left: Control, right: Control) -> void:
	var places := []
	for id: int in SITES:
		places.append(Campaign.mission(id).customer)
	_choice(left, "Worksite", places, range(SITES.size()), _site, func(i: int) -> void: _site = i)
	_trucks(left)
	var weather := [Board.DAY, Board.NIGHT]
	if Board.site_of(_preview) in Board.RAIN_SITES:
		weather.append_array([Board.RAIN, Board.NIGHT_RAIN])
	if _condition not in weather:
		_condition = Board.DAY
	_choice(left, "Conditions", ["Day", "Night", "Rain", "Night rain"].slice(0, weather.size()),
		weather, _condition, func(i: String) -> void: _condition = i)
	var mass: int = _preview.mass
	_choice(left, "Freight", ["%d kg" % mass, "%d kg" % (mass / 2), "Empty course"],
		[0, 1, 2], _mass, func(i: int) -> void: _mass = i)
	_label(right, "Open shift · " + str(_preview.freight), 19)
	var map := ContractMap.new()
	map.custom_minimum_size = Vector2(182, 112)
	right.add_child(map)
	var summary := _preview.duplicate()
	if _mass == 2:
		summary.pickups = []
		summary.drops = []
	map.show_site(summary)
	_label(right, "Practice layouts", 20)
	for i: int in 3:
		_button(right, ["Braking lines", "Reverse parking", "Shelf placement"][i], func() -> void:
			_layout = practice(i)
			_mode = 1
			_show_page())


func _grid_setup(left: Control, right: Control) -> void:
	_trucks(left)
	if _mode == 2:
		_choice(left, "Course", TEMPLATES, range(3), _template, func(i: int) -> void: _template = i)
		_button(left, "Edit a copy", func() -> void:
			_layout = course(_template)
			_mode = 1
			_show_page())
	else:
		_choice(left, "Object", STOCK, range(STOCK.size()), _stock, func(i: int) -> void:
			_stock = i
			_tool = 0)
		_choice(left, "Action", TOOLS, range(TOOLS.size()), _tool, func(i: int) -> void: _tool = i)
		_choice(left, "Shelf", ["0.55 m", "0.95 m", "1.35 m"], range(3), _shelf, func(i: int) -> void: _shelf = i)
		_button(left, "Reset layout", func() -> void:
			_layout.clear()
			_show_page())
	var grid := course(_template) if _mode == 2 else _layout
	_label(left, "%d / %d bodies" % [cost(grid), LIMIT])
	var cells := GridContainer.new()
	cells.columns = COLUMNS
	cells.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(cells)
	for i: int in CELLS:
		var occupied := grid.has(i)
		var title := "↑" if i == HOME else "·"
		if occupied:
			var piece: Vector2i = grid[i]
			title = SYMBOLS[piece.x] + ["↑","→","↓","←"][piece.y]
		var button := _button(cells, title, _edit.bind(i), occupied)
		button.disabled = _mode == 2 or reserved(i)
		if occupied:
			button.accessibility_name = STOCK[grid[i].x] + " " + str(i)


func _edit(i: int) -> void:
	if _tool == 3:
		_layout.erase(i)
	elif _tool == 2 and _layout.has(i):
		_stock = _layout[i].x
		_turn = _layout[i].y
		_tool = 0
		_message = "Tap an empty space to place another " + STOCK[_stock].to_lower()
	elif _tool == 1 and _layout.has(i):
		_layout[i] = Vector2i(_layout[i].x, (_layout[i].y + 1) % 4)
	elif _tool == 0:
		if _layout.has(i):
			_message = "Space occupied"
		elif cost(_layout) + COST[_stock] <= LIMIT:
			_layout[i] = Vector2i(_stock, _turn)
		else:
			_message = "Object limit reached"
	_show_page()


func _start() -> void:
	var order := _preview.duplicate(true)
	order.sandbox = true
	order.profile = _profile
	order.name = MODES[_mode]
	order.deadline = 86400.0
	order.rate = 0
	order.loss = 0
	order.yard_mode = _mode
	if _mode == 0:
		order.condition = _condition
		if _mass == 1:
			order.mass *= 0.5
			if order.has("masses"):
				for i: int in order.masses.size():
					order.masses[i] *= 0.5
	if _mode > 0 or _mass == 2:
		order.pickups = []
		order.drops = []
		order.numbers = []
	if _mode > 0:
		order.shelf = HEIGHTS[_shelf]
		order.grid = course(_template) if _mode == 2 else _layout.duplicate()
		order.start = location(HOME) + Vector3.UP * 0.407
	if not _save():
		_message = "Could not save the layout"
		_show_page()
		return
	_launch.call(order)


static func reserved(cell: int) -> bool:
	# Keep all rear swing and fork points clear at the initial heading.
	return cell >= 40 and cell % COLUMNS in [4, 5, 6]


static func cost(grid: Dictionary) -> int:
	var bodies := 0
	for piece: Vector2i in grid.values():
		bodies += COST[piece.x]
	return bodies


static func valid_grid(raw: Variant) -> Dictionary:
	var clean := {}
	if not raw is Dictionary:
		return clean
	for cell: int in CELLS:
		var piece: Variant = raw.get(cell)
		if reserved(cell) or not piece is Vector2i or piece.x < 0 or piece.x >= STOCK.size():
			continue
		if piece.y in [0, 1, 2, 3] and cost(clean) + COST[piece.x] <= LIMIT:
			clean[cell] = piece
	return clean


static func location(cell: int) -> Vector3:
	return ORIGIN + Vector3(cell % COLUMNS - 4.5, 0, cell / COLUMNS - 2.5) * GRID_STEP


static func course(index: int) -> Dictionary:
	var grid := {}
	match index:
		0:
			for column: int in [3, 5, 7]:
				for row: int in 4:
					grid[row * COLUMNS + column] = Vector2i(7, 0)
		1:
			for slot: int in [3, 4, 5, 6, 7, 14, 15, 16, 25]:
				grid[slot] = Vector2i(6, 0)
		2:
			for i: int in 30:
				grid[i] = Vector2i([1, 2, 4, 5][i % 4], 0)
	return grid


static func practice(index: int) -> Dictionary:
	var grid := {}
	if index == 0:
		grid[35] = Vector2i(0, 0)
		for i: int in [4, 6, 14, 16, 24, 26]:
			grid[i] = Vector2i(5, 0)
	elif index == 1:
		for i: int in [11, 12, 13, 14, 22, 24, 32, 34]:
			grid[i] = Vector2i(5, 0)
	else:
		grid[35] = Vector2i(0, 0)
		for i: int in [3, 5, 7]:
			grid[i] = Vector2i(4, 0)
	return grid


static func attach(game: Node, order: Dictionary) -> void:
	var lot := Node3D.new()
	lot.name = "PlayYard"
	game.shift.add_child(lot)
	var targets: Array[RigidBody3D] = []
	if order.yard_mode != 0:
		_build_lot(lot, valid_grid(order.grid), targets, order.shelf)
	var overlay := CanvasLayer.new()
	overlay.layer = 4
	lot.add_child(overlay)
	var reset := Button.new()
	reset.text = "Reset yard"
	reset.anchor_left = 0.5
	reset.anchor_right = 0.5
	reset.offset_left = -85
	reset.offset_right = 85
	reset.offset_top = 8
	reset.offset_bottom = 50
	reset.pressed.connect(game.restart_story)
	overlay.add_child(reset)
	var edit := Button.new()
	edit.text = "Edit yard"
	edit.anchor_left = 0.5
	edit.anchor_right = 0.5
	edit.offset_left = 89
	edit.offset_right = 195
	edit.offset_top = 8
	edit.offset_bottom = 50
	edit.visible = order.yard_mode == 1
	edit.pressed.connect(_open_editor.bind(game, overlay, order))
	overlay.add_child(edit)
	var tick := Timer.new()
	tick.wait_time = 0.12
	tick.process_mode = Node.PROCESS_MODE_ALWAYS
	lot.add_child(tick)
	tick.timeout.connect(func() -> void:
		reset.visible = not game.get_tree().paused
		edit.visible = reset.visible and order.yard_mode == 1
		if not reset.visible or order.yard_mode != 2:
			return
		var moved := 0
		for prop: RigidBody3D in targets:
			var pose: Transform3D = prop.get_meta("spawn_pose")
			if prop.position.distance_to(pose.origin) > 0.48 or prop.basis.y.y < 0.65:
				prop.set_meta("down", true)
			if prop.has_meta("down"):
				moved += 1
		reset.text = "Reset · %d / %d down" % [moved, targets.size()])
	tick.start()


static func _open_editor(game: Node, overlay: CanvasLayer, order: Dictionary, path := "user://play_yard.cfg") -> void:
	if game.get_tree().paused:
		return
	game._set_paused(true)
	var editor := new()
	editor.name = "EditYard"
	editor.save_path = path
	editor.process_mode = Node.PROCESS_MODE_ALWAYS
	overlay.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	editor.setup(func(changed: Dictionary) -> void:
		order.merge(changed, true)
		game.restart_story()
		editor.queue_free(), func() -> void:
		game._set_paused(false)
		editor.queue_free(), order)


func _process(_delta: float) -> void:
	# Android Back resumes the shift through Dispatch.
	if _editing and not get_tree().paused:
		queue_free()


static func _build_lot(lot: Node3D, grid: Dictionary, targets: Array[RigidBody3D], shelf := 0.95) -> void:
	var foundation := StaticBody3D.new()
	foundation.position = ORIGIN
	lot.add_child(foundation)
	var art := Kit.Builder.new()
	_solid(foundation, art, Vector3(0, -0.14, 0), Vector3(26, 0.28, 20), Kit.CONCRETE)
	for side: int in [-1, 1]:
		_solid(foundation, art, Vector3(side * 12.7, 0.55, 0), Vector3(0.5, 1.10, 20), Kit.INK)
		_solid(foundation, art, Vector3(0, 0.55, side * 9.75), Vector3(26, 1.10, 0.5), Kit.INK)
		for x: int in range(-12, 13, 2):
			art.box(Vector3(x, 1.1, side * 9.75), Vector3(1, 0.06, 0.48), Kit.ENAMEL)
			art.box(Vector3(x, 3.25, side * 11), Vector3(1.98, 6.5, 1.2), Kit.INK_LIGHT)
	for x: int in range(-5, 6):
		art.box(Vector3(x * GRID_STEP, 0.002, 0), Vector3(0.045, 0.002, GRID_STEP * 6), Kit.IVORY)
	for z: int in range(-3, 4):
		art.box(Vector3(0, 0.002, z * GRID_STEP), Vector3(GRID_STEP * 10, 0.002, 0.045), Kit.IVORY)
	art.build(foundation, "PracticeLot")
	for cell: int in grid:
		var before := lot.get_child_count()
		var at := location(cell)
		var piece: Vector2i = grid[cell]
		var yaw := -PI * 0.5 * piece.y
		match piece.x:
			0:
				Props.stocked_pallet(lot, at, yaw, false)
			1:
				Props.carton(lot, at, Vector3(0.78, 0.68, 0.68), yaw, 54)
			2, 5:
				_round_prop(lot, at, piece.x == 5)
			3:
				var ramp := StaticBody3D.new()
				ramp.position = at
				ramp.rotation.y = yaw
				lot.add_child(ramp)
				var slope := Kit.Builder.new()
				_solid(ramp, slope, Vector3(0, 0.125, 0), Vector3(1.75, 0.055, 1.92), Kit.ENAMEL,
					Basis(Vector3.RIGHT, 0.14))
				slope.build(ramp, "Ramp")
			4:
				var rack := Props.body("Shelf", at, 345, 0.55)
				rack.rotation.y = yaw
				var steel := Kit.Builder.new()
				for x: float in [-0.77, 0.77]:
					_solid(rack, steel, Vector3(x, 0.76, 0), Vector3(0.105, 1.52, 1.18), Kit.INK)
				_solid(rack, steel, Vector3(0, shelf - 0.05, 0), Vector3(1.54, 0.10, 1.18), Kit.TIP)
				steel.build(rack, "Rack")
				Props.place(lot, rack)
			6:
				for h: int in 4:
					Props.carton(lot, at + Vector3(0.055 * h, h * 0.751, 0),
						Vector3(0.73, 0.75, 0.74), yaw, 44)
			7:
				for n: int in [-1, 0, 1]:
					var step := Vector3(0, 0, n * 0.70).rotated(Vector3.UP, yaw)
					Props.carton(lot, at + step, Vector3(0.68, 1.28, 0.16), yaw, 29)
		for i: int in range(before, lot.get_child_count()):
			var body := lot.get_child(i) as RigidBody3D
			if body != null:
				body.max_contacts_reported = 24
				targets.append(body)


static func _solid(body: PhysicsBody3D, art: RefCounted, centre: Vector3, size: Vector3,
		colour: Color, basis := Basis.IDENTITY) -> void:
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	collider.transform = Transform3D(basis, centre)
	body.add_child(collider)
	art.box(centre, size, colour, 0.0, basis)


static func _round_prop(lot: Node3D, at: Vector3, cone: bool) -> void:
	var body := Props.body("Cone" if cone else "Drum", at, 6 if cone else 65, 0.48)
	var art := Kit.Builder.new()
	if cone:
		_solid(body, art, Vector3.UP * 0.032, Vector3(0.45, 0.064, 0.45), Kit.TIRE)
		Props.box(body, Vector3(0.2, 0.6, 0.2), Vector3.UP * 0.36)
		for i: int in 8:
			art.cylinder(Vector3.UP * (0.104 + i * 0.08), 0.18 - i * 0.02, 0.081,
				Kit.IVORY if i in [3, 4] else Kit.TIP)
	else:
		var collider := CollisionShape3D.new()
		var drum := CylinderShape3D.new()
		drum.height = 0.92
		drum.radius = 0.34
		collider.position.y = 0.46
		collider.shape = drum
		body.add_child(collider)
		art.cylinder(Vector3.UP * 0.46, 0.34, 0.92, Kit.INK_LIGHT)
		for band: float in [0.08, 0.46, 0.84]:
			art.cylinder(Vector3.UP * band, 0.35, 0.06, Kit.ENAMEL)
	art.build(body, "Shell")
	Props.place(lot, body)
