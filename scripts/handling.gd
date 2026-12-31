extends RefCounted

const PRESETS := ["standard", "relaxed", "simulation"]


static func read(options: ConfigFile) -> Dictionary:
	var preset := str(options.get_value("handling", "preset", "standard"))
	if preset not in PRESETS:
		preset = "standard"
	var relaxed := preset == "relaxed"
	var simulation := preset == "simulation"
	var guides := bool(options.get_value("handling", "guides", relaxed))
	var soft_drive := bool(options.get_value("handling", "soft_drive", relaxed))
	return {
		"preset": preset, "assisted": relaxed or guides or soft_drive,
		"target_scale": 1.25 if relaxed else 1.0,
		"clearance": 0.06 if simulation else 0.0,
		"damage_scale": 0.90 if simulation else 1.0,
		"guides": guides, "soft_drive": soft_drive,
		"elevated": bool(options.get_value("handling", "elevated", false)),
		"vibration": clampi(int(options.get_value("handling", "vibration", 0)), 0, 2),
	}


static func _choice(parent: Control, title: String, labels: Array, current: int) -> OptionButton:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 44
	parent.add_child(row)
	var caption := Label.new()
	caption.text = title
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var choice := OptionButton.new()
	choice.custom_minimum_size.x = 154
	choice.accessibility_name = title
	for label: String in labels:
		choice.add_item(label)
	choice.select(current)
	row.add_child(choice)
	return choice


static func add_settings(parent: Control, options: ConfigFile, save: Callable) -> void:
	var values := read(options)
	var preset := _choice(parent, "Handling", ["Standard", "Relaxed", "Simulation"],
		PRESETS.find(values.preset))
	var overrides := {}
	for field: String in ["guides", "soft_drive", "elevated", "vibration"]:
		var title: String = {"guides": "Enhanced guides", "soft_drive": "Fine drive control",
			"elevated": "Raised chase view", "vibration": "Vibration"}[field]
		var labels := ["Off", "Light", "Strong"] if field == "vibration" else ["Off", "On"]
		var choice := _choice(parent, title, labels, int(values[field]))
		overrides[field] = choice
		choice.item_selected.connect(func(index: int) -> void:
			if field == "vibration":
				options.set_value("handling", field, index)
			else:
				options.set_value("handling", field, index == 1)
			save.call())
	preset.item_selected.connect(func(index: int) -> void:
		options.set_value("handling", "preset", PRESETS[index])
		for field: String in ["guides", "soft_drive"]:
			if options.has_section_key("handling", field):
				options.erase_section_key("handling", field)
			overrides[field].select(int(index == 1))
		save.call())


## Compress the centre of travel, blending back to the normal response by half stick.
static func drive_axis(request: float, soft_drive: bool) -> float:
	return request * lerpf(0.52, 1.0, smoothstep(0.0, 0.5, absf(request))) if soft_drive else request
