extends Control

const Yard := preload("res://scripts/workyard.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Shop := preload("res://scripts/machine_shop.gd")
const Crossing := preload("res://scripts/crossing.gd")
const PAPER := Color("314862")
const WALL := Color("8e9caa")
const PICKUP := Color("e8b923")
const DROP := Color("efe8d6")

var _contract: Dictionary
var _centre_x := 0.0


func show_site(contract: Dictionary) -> void:
	_contract = contract
	_centre_x = Yard.CENTRE if contract.get("yard", false) else 0.0
	if contract.get("shop", false):
		_centre_x = Contracts.SHOP_X
	queue_redraw()


func _draw() -> void:
	if _contract.is_empty():
		return
	var span := Rect2(Vector2(4, 3), Vector2(size.x - 8, size.y - 22))
	draw_rect(span, PAPER)
	draw_rect(span, WALL, false, 1.0)
	if _contract.get("yard", false):
		for edge: float in [-0.75, 0.75]:
			draw_dashed_line(_point(Vector3(20, 0, Crossing.CROSS_Z + edge), span),
				_point(Vector3(40, 0, Crossing.CROSS_Z + edge), span), WALL, 1.0, 4.0)
		for x: float in [23, 37]:
			for z: float in [-7.7, 7.7]:
				_block(Vector3(x, 0, z), Vector2(2.44, 5.6), span)
	elif _contract.get("shop", false):
		draw_rect(Rect2(_point(Vector3(_centre_x - 8, 0, -9.5), span), span.size * Vector2(0.8, 19.0 / 22)), WALL, false)
		for x: float in Contracts.SHOP_LANES:
			_block(Vector3(_centre_x + x, 0, -6.55), Vector2(2.6, 1.85), span)
			for side: float in [-1.0, 1.0]:
				_block(Vector3(_centre_x + x + side * Shop.GUIDE_X, 0, -2.88), Vector2(0.2, 2.08), span)
		for x: float in [-5.6, 5.6]:
			_block(Vector3(_centre_x + x, 0, -0.8), Vector2(1.75, 4.0), span)
	else:
		_block(Vector3(-3.2, 0, -3.5), Vector2(2.1, 6), span)
		_block(Vector3(3.2, 0, -3.5), Vector2(2.1, 6), span)
		_block(Vector3(3.2, 0, 4.8), Vector2(2.1, 3), span)
		if _contract.get("ramp", false):
			_block(Vector3(2.85, 0, -8.6), Vector2(6.2, 2.8), span)
	if _contract.has("closure"):
		var point := _point(_contract.closure, span)
		draw_line(point - Vector2(7, 0), point + Vector2(7, 0), PICKUP, 1.5)
	for at: Vector3 in _contract.pickups:
		draw_circle(_point(at, span), 3.2, PICKUP, true, -1, true)
	for at: Vector3 in _contract.drops:
		draw_rect(Rect2(_point(at, span) - Vector2(3, 3), Vector2(6, 6)), DROP)
	var baseline := size.y - 4
	draw_circle(Vector2(8, baseline - 4), 3, PICKUP)
	draw_rect(Rect2(68, baseline - 7, 6, 6), DROP)
	draw_string(ThemeDB.fallback_font, Vector2(15, baseline), "Pickup", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DROP)
	draw_string(ThemeDB.fallback_font, Vector2(77, baseline), "Drop", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DROP)


func _block(at: Vector3, extent: Vector2, span: Rect2) -> void:
	var corner := _point(at - Vector3(extent.x, 0, extent.y) * 0.5, span)
	draw_rect(Rect2(corner, extent * span.size / Vector2(20, 22)), WALL)


func _point(at: Vector3, span: Rect2) -> Vector2:
	return span.position + Vector2((at.x - _centre_x + 10) / 20.0, (at.z + 11) / 22.0) * span.size
