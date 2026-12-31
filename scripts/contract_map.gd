extends Control

const TimberYard := preload("res://scripts/timber_yard.gd")
const Yard := preload("res://scripts/workyard.gd")
const Venues := preload("res://scripts/venue_catalogue.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Shop := preload("res://scripts/machine_shop.gd")
const Crossing := preload("res://scripts/crossing.gd")
const Cedar := preload("res://art/kit/receiving_shell.gd")
const TransferApron := preload("res://art/kit/transfer_apron.gd")
const PAPER := Color("314862")
const WALL := Color("8e9caa")
const PICKUP := Color("e8b923")
const DROP := Color("efe8d6")

var _contract: Dictionary
var _centre_x := 0.0
var _width := 20.0
var _depth := Vector2(-11.0, 11.0)


func show_site(contract: Dictionary) -> void:
	_contract = contract
	_centre_x = Yard.CENTRE if contract.get("yard", false) else 0.0
	if contract.get("shop", false):
		_centre_x = Contracts.SHOP_X
	elif contract.get("timber_yard", false):
		_centre_x = Contracts.TIMBER_X
	_depth = Vector2(Cedar.RECEIVING_END, Cedar.COURT_END) if is_zero_approx(_centre_x) else Vector2(-11.0, 11.0)
	var venue: String = contract.get("venue", "")
	_width = 20.0
	if Venues.SITES.has(venue):
		_centre_x = Venues.SITES[venue].x
		var extent := Venues.extent(venue)
		_width = extent.x
		_depth = Vector2(-extent.y * 0.5, extent.y * 0.5)
	queue_redraw()


func _draw() -> void:
	if _contract.is_empty():
		return
	var span := Rect2(Vector2(4, 3), Vector2(size.x - 8, size.y - 22))
	draw_rect(span, PAPER)
	draw_rect(span, WALL, false, 1.0)
	if _contract.has("venue"):
		var venue: String = _contract.venue
		for footprint: Rect2 in Venues.obstacles(venue):
			var at := footprint.get_center()
			_block(Venues.world(venue, Vector3(at.x, 0, at.y)), footprint.size, span)
		if venue == Venues.PINE:
			var crossing := Venues.PINE_CROSSING
			var start := _point(Venues.world(venue, Vector3(crossing.position.x, 0, crossing.get_center().y)), span)
			var end := _point(Venues.world(venue, Vector3(crossing.end.x, 0, crossing.get_center().y)), span)
			draw_dashed_line(start, end, DROP, 2.0, 3.0)
	elif _contract.get("yard", false):
		for edge: float in [-Yard.FreightYard.ROAD_HALF, Yard.FreightYard.ROAD_HALF]:
			draw_dashed_line(_point(Vector3(20, 0, Crossing.CROSS_Z + edge), span),
				_point(Vector3(40, 0, Crossing.CROSS_Z + edge), span), WALL, 1.0, 4.0)
		for at: Vector3 in Yard.CONTAINERS:
			_block(at, Vector2(2.44, 6.06), span)
		if _contract.get("rough_yard", false):
			var start := _point(Vector3(TransferApron.WEST, 0, TransferApron.RAMP_START), span)
			var end := _point(Vector3(TransferApron.EAST, 0, TransferApron.DECK_END), span)
			var deck := _point(Vector3(TransferApron.WEST, 0, TransferApron.DECK_START), span)
			draw_rect(Rect2(start, end - start), WALL, false)
			draw_rect(Rect2(deck, end - deck), Color("627488"))
			draw_dashed_line(deck, Vector2(end.x, deck.y), WALL, 1.0, 3.0)
	elif _contract.get("timber_yard", false):
		var mud := _point(Vector3(_centre_x + TimberYard.MUD_X.x, 0, -TimberYard.MUD_HALF_DEPTH), span)
		var mud_end := _point(Vector3(_centre_x + TimberYard.MUD_X.y, 0, TimberYard.MUD_HALF_DEPTH), span)
		draw_rect(Rect2(mud, mud_end - mud), Color("726655"))
		for at: Vector3 in TimberYard.BUNKERS:
			_block(at + Vector3.RIGHT * _centre_x, Vector2(TimberYard.BUNKER_SIZE.x, TimberYard.BUNKER_SIZE.z), span)
	elif _contract.get("shop", false):
		draw_rect(Rect2(_point(Vector3(_centre_x - 8, 0, -9.5), span), span.size * Vector2(0.8, 19.0 / 22)), WALL, false)
		for x: float in Contracts.SHOP_LANES:
			_block(Vector3(_centre_x + x, 0, -6.55), Vector2(2.6, 1.85), span)
			for side: float in [-1.0, 1.0]:
				_block(Vector3(_centre_x + x + side * Shop.GUIDE_X, 0, -2.88), Vector2(0.2, 2.08), span)
		for x: float in [-5.6, 5.6]:
			_block(Vector3(_centre_x + x, 0, -0.8), Vector2(1.75, 4.0), span)
	else:
		for x: float in [-3.2, 3.2]:
			_block(Vector3(x, 0, -5.5), Vector2(2.1, 10), span)
		_block(Vector3(3.2, 0, 4.8), Vector2(2.1, 3), span)
		if _contract.get("high_bay", false):
			var extent := Vector2(Contracts.HIGH_BAY_BAY_WIDTH, Contracts.HIGH_BAY_BAY_DEPTH)
			for x: float in Contracts.HIGH_BAY_X:
				_block(Vector3(x, 0, Contracts.HIGH_BAY_RACK_Z), extent, span)
			draw_dashed_line(_point(Vector3(-2.08, 0, Contracts.HIGH_BAY_STOP_Z), span),
				_point(Vector3(2.08, 0, Contracts.HIGH_BAY_STOP_Z), span), WALL, 1.0, 2.0)
		_block(Vector3(Cedar.DOCK.x, 0, (Cedar.DOCK.z + Cedar.TRAILER_END) * 0.5),
			Vector2(Cedar.DOCK_WIDTH, Cedar.TRAILER_END - Cedar.DOCK.z), span)
		var ramp_start := _point(Vector3(Cedar.RAMP_X, 0, Cedar.DOCK.z), span)
		var ramp_end := _point(Vector3(Cedar.RAMP_X, 0, Cedar.RAMP_END), span)
		draw_dashed_line(ramp_start, ramp_end, WALL, 3.0, 2.5)
		var edge := -10.0
		for opening: float in [Cedar.DOCK.x, Cedar.RAMP_X, 10.0 + Cedar.DOCK_WIDTH * 0.5]:
			draw_line(_point(Vector3(edge, 0, Cedar.DOCK.z), span),
				_point(Vector3(opening - Cedar.DOCK_WIDTH * 0.5, 0, Cedar.DOCK.z), span), WALL, 1.0)
			edge = opening + Cedar.DOCK_WIDTH * 0.5
	if _contract.has("closure"):
		var point := _point(_contract.closure, span)
		draw_line(point - Vector2(7, 0), point + Vector2(7, 0), PICKUP, 1.5)
	for at: Vector3 in _contract.pickups:
		draw_circle(_point(at, span), 3.2, PICKUP, true, -1, true)
	for at: Vector3 in _contract.drops:
		draw_rect(Rect2(_point(at, span) - Vector2(3, 3), Vector2(6, 6)), DROP)
	if _contract.has("mission"):
		var font := ThemeDB.fallback_font
		var origin := _point(_contract.start, span)
		var forward := Vector2.UP.rotated(-_contract.get("heading", 0.0))
		var side := forward.orthogonal() * 3
		draw_colored_polygon(PackedVector2Array([origin + forward * 6, origin + side, origin - side]), Color("69f3d2"))
		for i: int in _contract.pickups.size():
			for point: Vector3 in [_contract.pickups[i], _contract.drops[i]]:
				var at := _point(point, span) + Vector2(3, -2)
				draw_string_outline(font, at, str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, WALL)
				draw_string(font, at, str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, DROP)
	if _contract.get("dock_check_in", false):
		var box := Venues.check_in(_contract)
		var start := _point(Vector3(box.position.x, 0, box.position.y), span)
		var end := _point(Vector3(box.end.x, 0, box.end.y), span)
		draw_rect(Rect2(start, end - start), PICKUP, false, 1.0)
	var baseline := size.y - 4
	draw_circle(Vector2(8, baseline - 4), 3, PICKUP)
	draw_rect(Rect2(68, baseline - 7, 6, 6), DROP)
	draw_string(ThemeDB.fallback_font, Vector2(15, baseline), "Pickup", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DROP)
	draw_string(ThemeDB.fallback_font, Vector2(77, baseline), "Drop", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DROP)


func _block(at: Vector3, extent: Vector2, span: Rect2) -> void:
	var corner := _point(at - Vector3(extent.x, 0, extent.y) * 0.5, span)
	draw_rect(Rect2(corner, extent * span.size / Vector2(_width, _depth.y - _depth.x)), WALL)


func _point(at: Vector3, span: Rect2) -> Vector2:
	return span.position + Vector2((at.x - _centre_x) / _width + 0.5, inverse_lerp(_depth.x, _depth.y, at.z)) * span.size
