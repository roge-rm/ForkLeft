extends RefCounted
## Reach truck art from art/models/reach.glb, built by art/blender/reach.py. Each part is in
## truck metres, in the frame of the node it hangs on. Ground is at y = -0.437.
##
## Nodes the parts expect:
## - Body and Guard: the truck (TruckArt), unscaled.
## - Reach: a node in the truck at MAST that slides forward (-z) by up to REACH, carrying
##   the MastMount. It is not tilted.
## - MastOuter, MastMiddle, MastInner: the tilting outer rails and two stages above them,
##   each raised by stage_rise() over the one below.
## - Carriage on the carriage, Carrier on the side-shift backrest, Fork on each tine, as
##   mast.gd places them.
## - TireLoad, TireDrive, TireCaster on wheel hubs whose local Y is the axle.

const Parts := preload("res://art/kit/model_parts.gd")
## MastMount position with the mast pulled in, and how far forward the reach slides it.
const MAST := Vector3(0.0, -0.40, -0.58)
const REACH := 0.70
## Fork height (mast.gd height) the carriage climbs the inner stage before the stages rise,
## and how far the middle and inner stages each rise. Top fork height is LIFT.
const FREE_LIFT := 1.60
const STAGE_RISE := 1.60
const LIFT := FREE_LIFT + 2.0 * STAGE_RISE
## Lift chain x either side of the mast centre and z in the mast frame, and the sheave
## height in the inner stage frame. The chains hang from the free-lift cylinder head.
const CHAIN := Vector2(0.11, 0.10)
const CHAIN_TOP := 2.20
## Wheel hubs in truck metres (left side; the right is mirrored for the load wheels),
## with tire radius and width.
const LOAD_HUB := Vector3(-0.495, -0.352, -1.03)
const LOAD_TIRE := Vector2(0.085, 0.09)
const DRIVE_HUB := Vector3(0.30, -0.287, 0.78)
const DRIVE_TIRE := Vector2(0.15, 0.12)
const CASTER_HUB := Vector3(-0.30, -0.347, 0.78)
const CASTER_TIRE := Vector2(0.09, 0.07)
## Standing operator (operator_art.gd) turned to face left in the stand-up compartment, feet
## on the floor plate and back against the backrest, in truck metres.
const OPERATOR := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-0.10, -0.17, 0.70))

static var _parts := Parts.new(preload("res://art/models/reach.glb"))


## Mesh for one part of the model.
static func mesh(label: String) -> Mesh:
	return _parts.mesh(label)


## Body and Guard under a new node. `art_scale` is the scale TruckArt puts on bodywork,
## which the model node undoes.
static func build(parent: Node3D, art_scale := Vector3.ONE) -> Node3D:
	var model := Node3D.new()
	model.name = "ReachTruck"
	model.scale = Vector3.ONE / art_scale
	parent.add_child(model)
	_parts.part(model, "Body", "Body")
	_parts.part(model, "Guard", "Guard")
	return model


## Tire on a wheel hub, whose local Y is the axle: "TireLoad", "TireDrive" or "TireCaster".
## Right-hand tires turn over so the rim faces out.
static func tire(hub: Node3D, label: String, side: float) -> Node3D:
	var holder := _parts.part(hub, label, "ReachTire")
	if side > 0.0:
		holder.basis = Basis(Vector3.RIGHT, PI)
	return holder


## Mast foot and baseleg rollers on the reach node.
static func reach(slide: Node3D) -> Node3D:
	return _parts.part(slide, "Reach", "ReachArt")


## Mast stages on the outer rails, middle and inner stages and carriage. Returns
## [outer, middle, inner, carriage].
static func build_mast(rails: Node3D, middle: Node3D, inner: Node3D, carriage: Node3D) -> Array[Node3D]:
	var made: Array[Node3D] = [_parts.part(rails, "MastOuter", "ReachArt"), _parts.part(middle, "MastMiddle", "ReachArt"),
		_parts.part(inner, "MastInner", "ReachArt"), _parts.part(carriage, "Carriage", "ReachArt")]
	return made


## How far the middle stage rises over the outer, and the inner over the middle, at fork
## height `height`.
static func stage_rise(height: float) -> float:
	return clampf((height - FREE_LIFT) * 0.5, 0.0, STAGE_RISE)


## Orange fork on a tine, sized to mast.gd's TINE_SIZE.
static func fork(tine: Node3D) -> Node3D:
	return _parts.part(tine, "Fork", "ReachArt")


## Side-shift fork bars on the backrest the forks hang from.
static func carrier(backrest: Node3D) -> Node3D:
	return _parts.part(backrest, "Carrier", "ReachCarrier")
