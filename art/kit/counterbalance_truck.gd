extends RefCounted
## LPG Counterbalance art from art/models/counterbalance.glb, built by
## art/blender/counterbalance.py. Each part is in truck metres, in the frame of the node it
## hangs on. The Counterbalance's bodywork is not scaled.

const Parts := preload("res://art/kit/model_parts.gd")
## Lift chain x either side of the mast centre and z in the mast frame, behind the fork bars.
const CHAIN := Vector2(0.20, 0.075)

static var _parts := Parts.new(preload("res://art/models/counterbalance.glb"))


## Body (with the LPG tank) and overhead guard, as Body and Guard under `parent`.
static func build(parent: Node3D) -> void:
	_parts.part(parent, "Body", "Body")
	_parts.part(parent, "Guard", "Guard")


## Repaints the yellow lower body with `enamel` and the graphite upper body with `upper`.
## A clear colour keeps the model's own paint.
static func paint(body: Node3D, enamel: Color, upper: Color) -> void:
	var piece: MeshInstance3D = body.get_child(0)
	for surface: int in piece.mesh.get_surface_count():
		var coat := piece.mesh.surface_get_material(surface) as BaseMaterial3D
		if coat == null:
			continue
		var colour := Color.TRANSPARENT
		if coat.resource_name == "yellow_enamel":
			colour = enamel
		elif coat.resource_name == "graphite":
			colour = upper
		if colour.a > 0.0:
			var copy := coat.duplicate() as BaseMaterial3D
			copy.albedo_color = colour
			piece.set_surface_override_material(surface, copy)


## Tire on a wheel hub, whose local Y is the axle. Right-hand tires turn over so the rim faces out.
static func tire(hub: Node3D, front: bool, side: float) -> Node3D:
	var holder := _parts.part(hub, "TireFront" if front else "TireRear", "DriveTire" if front else "SteerTire")
	if side > 0.0:
		holder.basis = Basis(Vector3.RIGHT, PI)
	return holder


## Mast parts on the outer rails, inner rails and carriage, each in a holder called Art.
static func build_mast(rails: Node3D, inner_rails: Node3D, carriage: Node3D) -> void:
	_parts.part(rails, "MastOuter", "Art")
	_parts.part(inner_rails, "MastInner", "Art")
	_parts.part(carriage, "Carriage", "Art")


## Orange fork on a tine, sized to mast.gd's TINE_SIZE.
static func fork(tine: Node3D) -> Node3D:
	return _parts.part(tine, "Fork", "Art")
