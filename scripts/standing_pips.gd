extends Control

## Five small blocks for a client's standing, filled up to the level. The third and fifth
## blocks have a notch on top since they open priority work and the standing contract.

const FILLED := Color("F0C747")
const EMPTY := Color("31495A")
const COUNT := 5

var level := 0:
	set(value):
		level = clampi(value, 0, COUNT)
		queue_redraw()
var block := 10.0
var gap := 3.0


func _init(size_px := 10.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	block = size_px
	custom_minimum_size = Vector2(block * COUNT + gap * (COUNT - 1), block + 3.0)


func _draw() -> void:
	var left := (size.x - custom_minimum_size.x) * 0.5
	var top := (size.y - block) * 0.5 + 1.5
	for index: int in COUNT:
		var rect := Rect2(left + index * (block + gap), top, block, block)
		if index < level:
			draw_rect(rect, FILLED.darkened(0.28))
			draw_rect(rect.grow(-maxf(1.0, block * 0.14)), FILLED)
		else:
			draw_rect(rect, EMPTY)
			draw_rect(rect, FILLED.darkened(0.45), false, maxf(1.0, block / 10.0))
		if index + 1 in [3, 5]:
			draw_rect(Rect2(rect.position.x + block * 0.3, top - 3.0, block * 0.4, 2.0),
				FILLED if index < level else FILLED.darkened(0.45))
