extends Control

signal chosen(id: int)

const Campaign := preload("res://scripts/campaign.gd")
const INK := Color("172640")
const GOLD := Color("F4C348")
const PLACES := {
	"willow": [Vector2(.16, .16), "Willow"], "granite": [Vector2(.42, .13), "Granite"],
	"northline": [Vector2(.76, .14), "Northline"], "riverbend": [Vector2(.19, .40), "Riverbend"],
	"pine": [Vector2(.48, .36), "Pine"], "alder": [Vector2(.81, .40), "Alder"],
	"cedar": [Vector2(.16, .64), "Cedar"], "juniper": [Vector2(.49, .62), "Juniper"],
	"redstone": [Vector2(.82, .64), "Redstone"], "meridian": [Vector2(.13, .87), "Meridian"],
	"foundry": [Vector2(.43, .86), "Foundry"], "port_mason": [Vector2(.74, .88), "Port Mason"],
}
var _jobs := {}


func setup(choices: Array, done: Array) -> void:
	for id: int in choices + done:
		var site := Campaign.Board.site_of(Campaign.mission(id))
		if not _jobs.has(site):
			_jobs[site] = id
	for site: String in PLACES:
		var pos: Vector2 = PLACES[site][0]
		var button := Button.new()
		add_child(button)
		button.text = PLACES[site][1]
		button.set_anchors_and_offsets_preset(PRESET_CENTER)
		button.anchor_left = pos.x
		button.anchor_right = pos.x
		button.anchor_top = pos.y
		button.anchor_bottom = pos.y
		button.offset_left = -52
		button.offset_right = 52
		button.offset_top = -21
		button.offset_bottom = 21
		button.disabled = not _jobs.has(site)
		var plate := StyleBoxFlat.new()
		plate.set_corner_radius_all(6)
		plate.bg_color = GOLD if _jobs.get(site, 0) in choices else INK
		button.add_theme_stylebox_override("normal", plate)
		if plate.bg_color == GOLD:
			button.add_theme_color_override("font_color", INK)
		button.add_theme_font_size_override("font_size", 14)
		button.pressed.connect(func() -> void: chosen.emit(_jobs[site]))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("304d52"))
	var river := PackedVector2Array([Vector2(0, 0.3), Vector2(0.31, 0.29), Vector2(0.34, 0.75),
		Vector2(0.63, 0.74), Vector2(.98, 1)])
	for i: int in river.size():
		river[i] *= size
	draw_polyline(river, Color("427c9e"), 19.0, true)
	var sites := PLACES.values()
	for i: int in sites.size():
		for j: int in [i + 1, i + 3]:
			if j >= sites.size() or (j == i + 1 and j % 3 == 0):
				continue
			var start: Vector2 = sites[i][0] * size
			var end: Vector2 = sites[j][0] * size
			draw_line(start, end, Color("99aaa2"), 6.0, true)
			draw_dashed_line(start, end, INK, 1.5, 5.0)
