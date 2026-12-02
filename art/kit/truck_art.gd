extends Node3D
## Truck bodywork and wheel hardware. The driving profile sets collision and suspension.

const Truck := preload("res://scripts/truck.gd")
const Kit := preload("res://art/kit/service_kit.gd")
const StarterArt := preload("res://art/kit/starter_truck.gd")
const CompactArt := preload("res://art/kit/compact_truck.gd")
const CounterArt := preload("res://art/kit/counterbalance_truck.gd")
const ReachArt := preload("res://art/kit/reach_truck.gd")
const StandUpArt := preload("res://art/kit/stand_up_truck.gd")
const ModelParts := preload("res://art/kit/model_parts.gd")
const VARIANT_ART := {
	Truck.PNEUMATIC: [preload("res://art/models/diesel.glb"), "PneumaticDiesel", "PneumaticTire"],
	Truck.ROUGH_HEAVY: [preload("res://art/models/rough_heavy.glb"), "RoughHeavy", "RoughHeavyTire"],
	Truck.ROUGH_NIMBLE: [preload("res://art/models/rough_nimble.glb"), "RoughNimble", "RoughNimbleTire"],
	Truck.STAND_UP: [StandUpArt.MODEL, "StandUp", "StandUpTire"],
	Truck.INDUSTRIAL: [preload("res://art/models/industrial_heavy.glb"), "IndustrialHeavy", "IndustrialTire"],
	Truck.HANDLER: [preload("res://art/models/container_handler.glb"), "ContainerHandler", "HandlerTire"],
}
const AXLE_HALF_SPAN := 0.21

@export var wheels_path := NodePath("../Wheels")
## Counterbalance lower body and upper body colours; clear keeps the model's yellow and
## graphite. The rival sets these before the truck enters the tree.
@export var enamel := Color.TRANSPARENT
@export var cap := Color.TRANSPARENT

var _axles: Array[Dictionary] = []
var _compact: Node3D
var _compact_tires: Array[Node3D] = []
var _starter: Node3D
var _starter_tires: Array[Node3D] = []
var _rear_mount: MeshInstance3D
var _mini_drive_axle: MeshInstance3D
var _reach: Node3D
var _reach_tires: Array[Node3D] = []
var _variant_bodies: Dictionary[int, Node3D] = {}
var _variant_tires: Dictionary[int, Array] = {}


func _ready() -> void:
	CounterArt.build(self)
	if enamel.a > 0.0 or cap.a > 0.0:
		CounterArt.paint($Body, enamel, cap)
	# truck.gd positions each wheel mesh from its ground contact. The Counterbalance tire is
	# the hub's first child.
	var front_ends: Array[Node3D] = []
	var rear_ends: Array[Node3D] = []
	for wheel: Node3D in get_node(wheels_path).get_children():
		var hub: Node3D = wheel.get_child(0)
		var front := wheel.position.z < 0.0
		CounterArt.tire(hub, front, signf(wheel.position.x))
		if front:
			front_ends.append(_build_spindle(hub, signf(wheel.position.x), Truck.FRONT_WHEEL_WIDTH))
		else:
			rear_ends.append(_build_spindle(hub, signf(wheel.position.x), Truck.REAR_WHEEL_WIDTH))
	_build_axle("FrontAxle", front_ends, -0.74)
	_build_axle("RearAxle", rear_ends, 0.74)
	_pose_axles()


func configure_profile(index: int, standard_scale: Vector3) -> void:
	var tiny := index == Truck.STARTER
	var compact := index == Truck.COMPACT
	var reach_truck := index == Truck.REACH
	var variant_truck := VARIANT_ART.has(index)
	if compact and _compact == null:
		_build_compact(standard_scale)
	if tiny and _starter == null:
		_build_starter()
	if reach_truck and _reach == null:
		_build_reach()
	if variant_truck and not _variant_bodies.has(index):
		_build_variant_truck(index)
	scale = Vector3.ONE if tiny or reach_truck or variant_truck else standard_scale
	if _reach != null:
		_reach.visible = reach_truck
		for tire: Node3D in _reach_tires:
			tire.visible = reach_truck
	for profile: int in _variant_bodies:
		_variant_bodies[profile].visible = index == profile
		for tire: Node3D in _variant_tires[profile]:
			tire.visible = index == profile
	var standard_body := not (tiny or compact or reach_truck or variant_truck)
	$Body.visible = standard_body
	$Guard.visible = standard_body
	if _compact != null:
		_compact.visible = compact
		for mesh: Node3D in _compact_tires:
			mesh.visible = compact
	$FrontAxle.visible = not tiny and not reach_truck
	$RearAxle.visible = not tiny and not reach_truck
	if _starter != null:
		_starter.visible = tiny
		for mesh: Node3D in _starter_tires:
			mesh.visible = tiny
	for wheel: Node3D in get_node(wheels_path).get_children():
		var hub: Node3D = wheel.get_child(0)
		hub.get_child(0).visible = standard_body
		var spindle: Node3D = hub.get_node("Spindle")
		spindle.visible = not tiny and not reach_truck
		var front := wheel.position.z < 0.0
		var width := Truck.FRONT_WHEEL_WIDTH if front else Truck.REAR_WHEEL_WIDTH
		var display_width: float = get_parent().wheel_width(not front, wheel) if variant_truck else width
		spindle.position.y = signf(wheel.position.x) * (display_width - width) * 0.5
	for axle: Dictionary in _axles:
		var pivot: Vector3 = axle.pivot
		pivot.z = signf(pivot.z) * (Truck.PROFILES[index].wheelbase if variant_truck else 0.74)
		axle.pivot = pivot
		axle.half_span = 0.145 if index == Truck.STAND_UP and pivot.z > 0.0 else AXLE_HALF_SPAN
	var operator := get_node_or_null("Operator") as Node3D
	if operator != null:
		var seat := Vector3(0, 0, -0.072 if tiny else 0.0)
		if variant_truck:
			seat = Truck.PROFILES[index].get("cab_offset", Vector3.ZERO)
		if index == Truck.STAND_UP:
			seat = StandUpArt.OPERATOR
		# True size inside the Compact's scaled bodywork; the operator picks its hand targets.
		operator.transform = ReachArt.OPERATOR if reach_truck else Transform3D(Basis.from_scale(Vector3.ONE / scale), seat)
		operator.call(&"seat", index)


func _build_reach() -> void:
	_reach = ReachArt.build(self)
	for wheel: Node3D in get_node(wheels_path).get_children():
		var label := "TireLoad"
		if wheel.position.z > 0.0:
			label = "TireDrive" if wheel.name == &"RearRight" else "TireCaster"
		_reach_tires.append(ReachArt.tire(wheel.get_child(0), label, signf(wheel.position.x)))


func _build_variant_truck(index: int) -> void:
	var spec: Array = VARIANT_ART[index]
	var parts := ModelParts.new(spec[0])
	var body := Node3D.new()
	body.name = spec[1]
	add_child(body)
	_variant_bodies[index] = body
	parts.part(body, "Body", "Body")
	var guard := parts.part(body, "Guard", "Guard")
	if index == Truck.HANDLER:
		var glazing := guard.get_child(0) as MeshInstance3D
		for surface: int in glazing.mesh.get_surface_count():
			var paint := glazing.mesh.surface_get_material(surface) as BaseMaterial3D
			if paint != null and paint.resource_name == "cab_glass":
				var window := paint.duplicate() as BaseMaterial3D
				window.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				window.albedo_color.a = 0.34
				glazing.set_surface_override_material(surface, window)
	var tires: Array[Node3D] = []
	for wheel: Node3D in get_node(wheels_path).get_children():
		var front := wheel.position.z < 0.0
		var tire := parts.part(wheel.get_child(0), "TireFront" if front else "TireRear", spec[2])
		if wheel.position.x > 0.0:
			tire.basis = Basis(Vector3.RIGHT, PI)
		tires.append(tire)
	_variant_tires[index] = tires


func _build_compact(art_scale: Vector3) -> void:
	_compact = CompactArt.build(self, art_scale)
	for wheel: Node3D in get_node(wheels_path).get_children():
		_compact_tires.append(CompactArt.tire(wheel.get_child(0), wheel.position.z < 0.0, signf(wheel.position.x)))


func _build_starter() -> void:
	_starter = StarterArt.build(self)
	for wheel: Node3D in get_node(wheels_path).get_children():
		if wheel.name != "RearRight":
			_starter_tires.append(StarterArt.tire(wheel.get_child(0), wheel.position.z < 0.0, signf(wheel.position.x)))
	_rear_mount = _link_piece(_starter, "SteeringMount", Vector3(0.13, 1.0, 0.13), Kit.MAST)
	_mini_drive_axle = _link_piece(_starter, "DriveAxle", Vector3(0.10, 1.0, 0.105), Kit.MAST)


func _process(_delta: float) -> void:
	if _reach != null and _reach.visible:
		return
	if _starter != null and _starter.visible:
		var wheels := get_node(wheels_path)
		var left: Node3D = wheels.get_node("FrontLeft").get_child(0)
		var right: Node3D = wheels.get_node("FrontRight").get_child(0)
		_pose_link(_mini_drive_axle, to_local(left.global_position) + Vector3.RIGHT * 0.07,
			to_local(right.global_position) + Vector3.LEFT * 0.07)
		var rear: Node3D = wheels.get_node("RearLeft").get_child(0)
		var hub := to_local(rear.global_position)
		_pose_link(_rear_mount, hub, Vector3(0, 0.11, hub.z))
		return
	_pose_axles()


func _build_spindle(hub: Node3D, side: float, width: float) -> Node3D:
	var inner_face := width * 0.5
	var end := inner_face + 0.105
	var spindle := Kit.Builder.new()
	spindle.cylinder(Vector3(0, side * (inner_face + 0.028), 0), 0.067, 0.077, Kit.MAST)
	spindle.cylinder(Vector3(0, side * (inner_face + end) * 0.5, 0), 0.043, end - inner_face + 0.015, Kit.STEEL)
	var parts := spindle.build(hub, "Spindle")
	var joint := Node3D.new()
	joint.name = "AxleJoint"
	joint.position.y = side * end
	parts.add_child(joint)
	return joint


func _build_axle(label: String, ends: Array[Node3D], centre_z: float) -> void:
	if ends.size() != 2:
		return
	var housing := Node3D.new()
	housing.name = label
	add_child(housing)
	var beam := _link_piece(housing, "Beam", Vector3(0.105, 1.0, 0.108), Kit.MAST)
	var mount := _link_piece(housing, "Mount", Vector3(0.18, 1.0, 0.17), Kit.MAST)
	var left_link := _link_piece(housing, "LeftLink", Vector3(0.078, 1.0, 0.088), Kit.MAST)
	var right_link := _link_piece(housing, "RightLink", Vector3(0.078, 1.0, 0.088), Kit.MAST)
	_axles.append({"ends": ends, "beam": beam, "mount": mount, "left_link": left_link,
		"right_link": right_link, "pivot": Vector3(0, 0.10, centre_z), "half_span": AXLE_HALF_SPAN})


func _link_piece(parent: Node3D, label: String, size: Vector3, colour: Color) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = label
	piece.mesh = Kit.bevel_box_mesh(size, 0.012)
	piece.material_override = Kit.material(colour)
	parent.add_child(piece)
	return piece


func _pose_axles() -> void:
	for axle: Dictionary in _axles:
		var left := to_local(axle.ends[0].global_position)
		var right := to_local(axle.ends[1].global_position)
		var centre := Vector3(0, (left.y + right.y) * 0.5, axle.pivot.z)
		var tilt := atan2(right.y - left.y, right.x - left.x)
		var half_beam := Vector3(cos(tilt), sin(tilt), 0) * float(axle.half_span)
		# The centre beam rocks on the chassis pin while the outer links follow the hubs.
		_pose_link(axle.beam, centre - half_beam, centre + half_beam)
		_pose_link(axle.left_link, centre - half_beam, left)
		_pose_link(axle.right_link, centre + half_beam, right)
		_pose_link(axle.mount, centre, axle.pivot)


func _pose_link(piece: MeshInstance3D, start: Vector3, end: Vector3) -> void:
	var delta := end - start
	var length := delta.length()
	var basis := Basis(Quaternion(Vector3.UP, delta / length)) if length > 0.0001 else Basis.IDENTITY
	basis.y *= length + 0.02
	piece.transform = Transform3D(basis, (start + end) * 0.5)
