extends RefCounted
## Compact electric art from art/models/compact.glb, built by art/blender/compact.py.
## Each part is in truck metres, in the frame of the node it hangs on. The model node
## undoes the profile scale that truck_art.gd puts on all bodywork. Wheels and mast are not scaled.

const Parts := preload("res://art/kit/model_parts.gd")
## Lift chain x either side of the mast centre and z in the mast frame: inside the inner
## rails, just behind the carriage plates.
const CHAIN := Vector2(0.20, 0.005)

static var _parts := Parts.new(preload("res://art/models/compact.glb"))


## Mesh for one part of the model.
static func mesh(label: String) -> Mesh:
	return _parts.mesh(label)


## Adds part `label` under a new node called `holder` and returns the holder.
static func part(parent: Node3D, label: String, holder: String) -> Node3D:
	return _parts.part(parent, label, holder)


static func build(parent: Node3D, art_scale: Vector3) -> Node3D:
	var model := Node3D.new()
	model.name = "CompactElectric"
	model.scale = Vector3.ONE / art_scale
	parent.add_child(model)
	part(model, "Body", "Body")
	part(model, "Guard", "Guard")
	return model


## Tire on a wheel hub, whose local Y is the axle. Right-hand tires turn over so the rim faces out.
static func tire(hub: Node3D, front: bool, side: float) -> Node3D:
	var holder := part(hub, "TireFront" if front else "TireRear", "CompactTire")
	if side > 0.0:
		holder.basis = Basis(Vector3.RIGHT, PI)
	return holder


## Mast parts on the outer rails, inner rails and carriage. Returns [outer, inner, load guard].
static func build_mast(rails: Node3D, inner_rails: Node3D, carriage: Node3D) -> Array[Node3D]:
	var made: Array[Node3D] = [part(rails, "MastOuter", "CompactArt"), part(inner_rails, "MastInner", "CompactArt"),
		part(carriage, "LoadGuard", "LoadGuard")]
	return made


## Orange fork on a tine, sized to mast.gd's TINE_SIZE.
static func fork(tine: Node3D) -> Node3D:
	return part(tine, "Fork", "CompactArt")


## Side-shift bar on the backrest the forks hang from.
static func carrier(backrest: Node3D) -> Node3D:
	return part(backrest, "Carrier", "CompactCarrier")
