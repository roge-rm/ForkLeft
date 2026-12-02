extends Control

## A row of three grade stars, filled up to the shift's grade.

const GOLD := Color("F0C747")
const EMPTY := Color("31495A")
const COUNT := 3

var stars := 0:
	set(value):
		stars = clampi(value, 0, COUNT)
		queue_redraw()
var star_size := 18.0:
	set(value):
		star_size = value
		custom_minimum_size = Vector2(star_size * COUNT + gap * (COUNT - 1), star_size)
		queue_redraw()
var gap := 3.0


func _init(size_px := 18.0) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	star_size = size_px


func _draw() -> void:
	var left := (size.x - custom_minimum_size.x) * 0.5
	var radius := star_size * 0.5
	for index: int in COUNT:
		var centre := Vector2(left + radius + index * (star_size + gap), size.y * 0.5)
		if index < stars:
			# Rim and face, like the notice coin.
			draw_colored_polygon(_star(centre, radius), GOLD.darkened(0.28))
			draw_colored_polygon(_star(centre, radius * 0.76), GOLD)
		else:
			var outline := _star(centre, radius * 0.92)
			draw_colored_polygon(outline, EMPTY)
			outline.append(outline[0])
			draw_polyline(outline, GOLD.darkened(0.35), maxf(1.0, star_size / 14.0), true)


func _star(centre: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point: int in 10:
		var reach := radius if point % 2 == 0 else radius * 0.45
		var angle := -PI * 0.5 + point * PI / 5.0
		points.append(centre + Vector2(cos(angle), sin(angle)) * reach)
	# Sit the star on its visual centre rather than its circle.
	var drop := radius * 0.09
	for point: int in points.size():
		points[point].y += drop
	return points
