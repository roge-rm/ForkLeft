extends RefCounted
## Mini Electric art from art/models/mini.glb, built by art/blender/mini.py. Each part is
## in truck metres, in the frame of the node it hangs on. The Mini's bodywork is not scaled.

const Parts := preload("res://art/kit/model_parts.gd")
## X offset from the mast centre and Z position of the lift chains in metres.
const CHAIN := Vector2(0.225, -0.05)

static var _parts := Parts.new(preload("res://art/models/mini.glb"))


static func build(parent: Node3D) -> Node3D:
	var model := Node3D.new()
	model.name = "MiniElectric"
	parent.add_child(model)
	_parts.part(model, "Body", "Body")
	_parts.part(model, "Guard", "Guard")
	return model


## Tire on a wheel hub, whose local Y is the axle. Right-hand tires turn over so the rim
## faces out. The centred rear tire has a rim on both faces.
static func tire(hub: Node3D, front: bool, side: float) -> Node3D:
	var holder := _parts.part(hub, "TireFront" if front else "TireRear",
		"MiniDriveTire" if front else "MiniSteerTire", "Body")
	if side > 0.0:
		holder.basis = Basis(Vector3.RIGHT, PI)
	return holder


## Mast parts on the outer rails, inner rails and carriage. Returns [outer, inner, carriage].
static func build_mast(rails: Node3D, inner_rails: Node3D, carriage: Node3D) -> Array[Node3D]:
	var made: Array[Node3D] = [_parts.part(rails, "MastOuter", "MiniArt"),
		_parts.part(inner_rails, "MastInner", "MiniArt"), _parts.part(carriage, "LoadGuard", "MiniArt")]
	return made


## Dark fork with an orange tip on a tine, sized to mast.gd's TINE_SIZE.
static func fork(tine: Node3D) -> Node3D:
	return _parts.part(tine, "Fork", "MiniArt")
