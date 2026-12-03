extends Control

## A small moon for night shifts, with rain drops under it for rain. Drawn, so it stays sharp.

const MOON := Color("F2E6B8")
const RAIN := Color("8EC3EA")

var night := false:
	set(value):
		night = value
		queue_redraw()
var rain := false:
	set(value):
		rain = value
		queue_redraw()
var side := 16.0


func _init(size_px := 16.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	side = size_px
	custom_minimum_size = Vector2(side * 1.6, side)


func _draw() -> void:
	var centre := Vector2(side * 0.5, side * 0.5)
	var radius := side * 0.42
	if night:
		# A crescent: the moon disc with a card-coloured disc cut over its upper right.
		draw_circle(centre, radius, MOON)
		draw_circle(centre + Vector2(radius * 0.55, -radius * 0.35), radius * 0.86, Color("273C4C"))
	if rain:
		var left := side * (0.95 if night else 0.3)
		for index: int in 3:
			var top := Vector2(left + index * side * 0.22, side * (0.18 + 0.2 * (index % 2)))
			draw_line(top, top + Vector2(-side * 0.12, side * 0.42), RAIN, maxf(1.5, side * 0.1), true)
