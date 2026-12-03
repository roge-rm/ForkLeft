extends RefCounted
## Paint colours for each truck, bought at the Dealer. Each truck model has one main body colour
## (its livery material); a new coat changes only that, so the black, steel and safety-yellow
## details stay as built. Colour 0 is the factory colour.

const Truck := preload("res://scripts/truck.gd")

const YELLOW := ["Yellow", Color("f2ac18")]
const RED := ["Red", Color("b5342a")]
const BLUE := ["Blue", Color("2c5c9c")]
const WHITE := ["White", Color("e4dccb")]
const TEAL := ["Teal", Color("1c7480")]
const ORANGE := ["Orange", Color("dc6420")]
const GREY := ["Grey", Color("8d939a")]
const SAND := ["Sand", Color("b39257")]
const PLUM := ["Plum", Color("6e3f7c")]
const GREEN := ["Green", Color("5c7a2e")]

## Livery material name and colours per truck, factory colour first.
const PALETTES := {
	Truck.STARTER: ["yellow_enamel", [YELLOW, RED, BLUE, WHITE]],
	Truck.COMPACT: ["yellow_enamel", [YELLOW, BLUE, RED, ORANGE]],
	Truck.COUNTERBALANCE: ["yellow_enamel", [YELLOW, RED, BLUE, WHITE]],
	Truck.REACH: ["reach_teal", [TEAL, BLUE, RED, WHITE]],
	Truck.PNEUMATIC: [
		"diesel_red", [["Red", Color("b3322b")], YELLOW, BLUE, GREY]],
	Truck.ROUGH_NIMBLE: ["rough_blue", [["Blue", Color("2e63a6")], YELLOW, RED, ORANGE]],
	Truck.ROUGH_HEAVY: ["rough_green", [GREEN, YELLOW, SAND, ORANGE]],
	Truck.STAND_UP: ["standup_plum", [PLUM, TEAL, BLUE, RED]],
	Truck.INDUSTRIAL: ["heavy_orange", [["Orange", Color("e0671f")], YELLOW, RED, GREY]],
	Truck.HANDLER: ["handler_ivory", [["Ivory", Color("e6deca")], YELLOW, BLUE, RED]],
}

static var _coats := {}


static func count(profile: int) -> int:
	return (PALETTES[profile][1] as Array).size()


static func colour(profile: int, index: int) -> Color:
	return PALETTES[profile][1][clampi(index, 0, count(profile) - 1)][1]


static func colour_name(profile: int, index: int) -> String:
	return PALETTES[profile][1][clampi(index, 0, count(profile) - 1)][0]


## Paints the truck art's visible bodywork in colour `index`. 0 puts the factory colour back.
static func apply(art: Node3D, profile: int, index: int) -> void:
	_paint(art, PALETTES[profile][0], colour(profile, index), index <= 0)


static func _paint(node: Node, livery: String, paint: Color, factory: bool) -> void:
	for child: Node in node.get_children():
		# The operator and anything hidden (other trucks' bodies) keep their own colours.
		if child is Node3D and (not (child as Node3D).visible or child.name == &"Operator"):
			continue
		var piece := child as MeshInstance3D
		if piece != null and piece.mesh != null:
			for surface: int in piece.mesh.get_surface_count():
				var base := piece.mesh.surface_get_material(surface) as BaseMaterial3D
				if base != null and base.resource_name == livery:
					piece.set_surface_override_material(surface, null if factory else _coat(base, paint))
		_paint(child, livery, paint, factory)


## A copy of the model's livery material in another colour, made once per colour.
static func _coat(base: BaseMaterial3D, paint: Color) -> Material:
	var key := str(base.get_instance_id()) + paint.to_html(false)
	if not _coats.has(key):
		var copy := base.duplicate() as BaseMaterial3D
		copy.albedo_color = paint
		_coats[key] = copy
	return _coats[key]
