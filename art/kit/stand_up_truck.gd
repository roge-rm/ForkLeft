extends RefCounted
## Stand-up Electric body and narrow mast from art/blender/stand_up.py.

const MODEL := preload("res://art/models/stand_up.glb")
const CHAIN := Vector2(0.13, 0.075)
const OPERATOR := Vector3(0, -0.21, 0.33)
const EYE := Vector3(0, 1.39, 0.33)

static var _parts := preload("res://art/kit/model_parts.gd").new(MODEL)


static func build_mast(rails: Node3D, inner_rails: Node3D, carriage: Node3D) -> Array[Node3D]:
	return [
		_parts.part(rails, "MastOuter", "StandUpArt"),
		_parts.part(inner_rails, "MastInner", "StandUpArt"),
		_parts.part(carriage, "Carriage", "StandUpArt"),
	]
