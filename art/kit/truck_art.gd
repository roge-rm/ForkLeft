extends Node3D
## Truck bodywork and wheel hardware. The driving profile sets collision and suspension.

const Truck := preload("res://scripts/truck.gd")
const Kit := preload("res://art/kit/service_kit.gd")
const StarterArt := preload("res://art/kit/starter_truck.gd")
const CompactArt := preload("res://art/kit/compact_truck.gd")
const AXLE_HALF_SPAN := 0.21

@export var wheels_path := NodePath("../Wheels")
## Body and counterweight cap colours. The rival sets these before the truck enters the tree.
@export var enamel := Kit.ENAMEL
@export var cap := Kit.ENAMEL_CREAM

var _axles: Array[Dictionary] = []
var _compact: Node3D
var _compact_tires: Array[Node3D] = []
var _starter: Node3D
var _starter_tires: Array[Node3D] = []
var _rear_mount: MeshInstance3D
var _mini_drive_axle: MeshInstance3D


func _ready() -> void:
	_build_body()
	_build_guard()
	_build_lpg_tank()
	# truck.gd positions each wheel mesh from its ground contact.
	var front: Node3D
	var rear: Node3D
	var front_ends: Array[Node3D] = []
	var rear_ends: Array[Node3D] = []
	for wheel: Node3D in get_node(wheels_path).get_children():
		var hub: Node3D = wheel.get_child(0)
		if wheel.position.z < 0.0:
			if front == null:
				front = _tire(Truck.FRONT_WHEEL_RADIUS, Truck.FRONT_WHEEL_WIDTH).build(hub, "DriveTire")
			else:
				hub.add_child(front.duplicate())
			front_ends.append(_build_spindle(hub, signf(wheel.position.x), Truck.FRONT_WHEEL_WIDTH))
		else:
			if rear == null:
				rear = _tire(Truck.REAR_WHEEL_RADIUS, Truck.REAR_WHEEL_WIDTH).build(hub, "SteerTire")
			else:
				hub.add_child(rear.duplicate())
			rear_ends.append(_build_spindle(hub, signf(wheel.position.x), Truck.REAR_WHEEL_WIDTH))
	_build_axle("FrontAxle", front_ends, -0.74)
	_build_axle("RearAxle", rear_ends, 0.74)
	_pose_axles()


func configure_profile(index: int, standard_scale: Vector3) -> void:
	var tiny := index == Truck.STARTER
	var compact := index == Truck.COMPACT
	if compact and _compact == null:
		_build_compact(standard_scale)
	if tiny and _starter == null:
		_build_starter()
	scale = Vector3.ONE if tiny else standard_scale
	$Body.visible = not tiny and not compact
	$Guard.visible = not tiny and not compact
	if _compact != null:
		_compact.visible = compact
		for mesh: Node3D in _compact_tires:
			mesh.visible = compact
	$LpgTank.visible = index == 0
	$FrontAxle.visible = not tiny
	$RearAxle.visible = not tiny
	if _starter != null:
		_starter.visible = tiny
		for mesh: Node3D in _starter_tires:
			mesh.visible = tiny
	for wheel: Node3D in get_node(wheels_path).get_children():
		var hub: Node3D = wheel.get_child(0)
		hub.get_child(0).visible = not tiny and not compact
		hub.get_node("Spindle").visible = not tiny
	var operator := get_node_or_null("Operator") as Node3D
	if operator != null:
		operator.position.z = -0.072 if tiny else 0.0


func _build_compact(art_scale: Vector3) -> void:
	_compact = CompactArt.build(self, art_scale)
	var front := CompactArt.tire(Truck.FRONT_WHEEL_RADIUS, Truck.FRONT_WHEEL_WIDTH)
	var rear := CompactArt.tire(Truck.REAR_WHEEL_RADIUS, Truck.REAR_WHEEL_WIDTH)
	for wheel: Node3D in get_node(wheels_path).get_children():
		var tire := front if wheel.position.z < 0.0 else rear
		_compact_tires.append(tire.build(wheel.get_child(0), "CompactTire"))


func _build_starter() -> void:
	_starter = StarterArt.build(self, enamel)
	var wheels := get_node(wheels_path)
	for at: String in ["FrontLeft", "FrontRight"]:
		var hub: Node3D = wheels.get_node(at).get_child(0)
		var tread := _tire(Truck.STARTER_FRONT_RADIUS, Truck.STARTER_FRONT_WIDTH, Kit.STEEL)
		_starter_tires.append(tread.build(hub, "MiniDriveTire"))
	var rear_hub: Node3D = wheels.get_node("RearLeft").get_child(0)
	var tread := _tire(Truck.STARTER_REAR_RADIUS, Truck.STARTER_REAR_WIDTH, Kit.MAST)
	_starter_tires.append(tread.build(rear_hub, "MiniSteerTire"))
	_rear_mount = _link_piece(_starter, "SteeringMount", Vector3(0.13, 1.0, 0.13), Kit.MAST)
	_mini_drive_axle = _link_piece(_starter, "DriveAxle", Vector3(0.10, 1.0, 0.105), Kit.MAST)


func _process(_delta: float) -> void:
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
		"right_link": right_link, "pivot": Vector3(0, 0.10, centre_z)})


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
		var half_beam := Vector3(cos(tilt), sin(tilt), 0) * AXLE_HALF_SPAN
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


func _build_body() -> void:
	var b := Kit.Builder.new()
	var body := Kit.HEAVY
	# The lower chassis steps inward at each axle to clear the tires.
	b.box(Vector3(0, -0.02, -0.665), Vector3(0.77, 0.36, 0.57), enamel, body)
	b.box(Vector3(0, -0.02, 0.03), Vector3(0.86, 0.36, 0.82), enamel, body)
	b.box(Vector3(0, -0.02, 0.715), Vector3(0.51, 0.36, 0.55), enamel, body)
	b.box(Vector3(0, 0.22, -0.665), Vector3(0.79, 0.12, 0.57), enamel, body)
	b.box(Vector3(0, 0.22, 0.03), Vector3(1.04, 0.12, 0.82), enamel, body)
	b.box(Vector3(0, 0.22, 0.715), Vector3(0.51, 0.12, 0.55), enamel, body)
	# The counterweight overhang leaves room for rear steer and axle articulation.
	b.box(Vector3(0, 0.27, 0.75), Vector3(1.04, 0.10, 0.16), enamel, body)
	b.box(Vector3(0, 0.27, 0.83), Vector3(0.72, 0.10, 0.32), enamel, body)
	for side: float in [-1.0, 1.0]:
		b.cylinder(Vector3(side * 0.36, 0.27, 0.83), 0.16, 0.10, enamel)
		b.cylinder(Vector3(side * 0.36, 0.35, 0.83), 0.165, 0.09, cap)
		b.box(Vector3(side * 0.36, 0.265, 0.995), Vector3(0.09, 0.05, 0.012), Kit.TIP)
		_fender(b, Vector3(side * 0.57, -0.06, -0.74), 0.39, 0.275)
		b.box(Vector3(side * 0.53, 0.255, 0.74), Vector3(0.42, 0.055, 0.52), enamel, body)
		b.box(Vector3(side * 0.48, -0.065, -0.23), Vector3(0.16, 0.043, 0.30), Kit.MAST, Kit.LIGHT)
		for z: float in [-0.33, -0.27, -0.21, -0.15]:
			b.box(Vector3(side * 0.49, -0.041, z), Vector3(0.13, 0.008, 0.011), Kit.STEEL)
	b.box(Vector3(0, 0.35, 0.83), Vector3(0.72, 0.09, 0.33), cap, Kit.MEDIUM)
	b.box(Vector3(0, 0.35, 0.75), Vector3(1.05, 0.09, 0.17), cap, Kit.MEDIUM)
	# Grille slot and tow pin on the counterweight.
	for y: float in [0.03, 0.06, 0.09]:
		b.box(Vector3(0, y, 0.995), Vector3(0.36, 0.014, 0.02), Kit.MAST, Kit.LIGHT)
	b.cylinder(Vector3(0, -0.10, 1.0), 0.035, 0.06, Kit.STEEL, 0.0, Basis(Vector3.RIGHT, PI * 0.5), 8)
	# Seat deck, seat and backrest.
	b.box(Vector3(0, 0.32, 0.30), Vector3(0.78, 0.08, 0.62), Kit.MAST, Kit.MEDIUM)
	b.box(Vector3(0, 0.41, 0.24), Vector3(0.50, 0.10, 0.48), Kit.SEAT, Kit.HEAVY)
	b.box(Vector3(0, 0.63, 0.47), Vector3(0.48, 0.40, 0.10), Kit.SEAT, Kit.HEAVY,
		Basis(Vector3.RIGHT, -0.12))
	# Dash, steering wheel and the three lift and tilt levers.
	b.box(Vector3(0, 0.38, -0.66), Vector3(0.86, 0.24, 0.24), enamel, body)
	# Kept low so it stays under the fork tips in the cab view.
	var column := Basis(Vector3.RIGHT, 0.9)
	b.cylinder(Vector3(0, 0.53, -0.50), 0.028, 0.22, Kit.MAST, 0.0, column, 8)
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.13
	wheel.outer_radius = 0.165
	wheel.rings = 20
	wheel.ring_segments = 6
	b.add(wheel, Transform3D(column, Vector3(0, 0.60, -0.42)), Kit.SEAT)
	for i: int in 3:
		var x := 0.26 + i * 0.06
		b.cylinder(Vector3(x, 0.54, -0.66), 0.010, 0.12, Kit.MAST, 0.0, Basis.IDENTITY, 6)
		b.cylinder(Vector3(x, 0.61, -0.66), 0.017, 0.035, Kit.SEAT, 0.0, Basis.IDENTITY, 8)
	# Hydraulic hoses from the dash down to the mast.
	for side: float in [-1.0, 1.0]:
		var from := Vector3(side * 0.22, 0.30, -0.79)
		var to := Vector3(side * 0.30, -0.12, -0.97)
		var along := to - from
		var bend := Basis(Vector3.RIGHT, atan2(along.z, along.y))
		b.cylinder((from + to) * 0.5, 0.018, along.length(), Kit.HOSE, 0.0, bend, 6)
	b.build(self, "Body")


func _fender(b: Kit.Builder, centre: Vector3, radius: float, width: float) -> void:
	const SEGMENT_ANGLE := PI / 8.0
	var chord := 2.0 * radius * tan(SEGMENT_ANGLE * 0.5)
	for segment: int in range(-3, 4):
		var turn := Basis(Vector3.RIGHT, segment * SEGMENT_ANGLE)
		b.box(centre + turn.y * radius, Vector3(width, 0.046, chord + 0.004), enamel, Kit.LIGHT, turn)


func _build_lpg_tank() -> void:
	var b := Kit.Builder.new()
	var across := Basis(Vector3.FORWARD, PI * 0.5)
	b.cylinder(Vector3(0, 0.49, 0.80), 0.105, 0.64, Kit.STEEL, 0.0, across)
	for side: float in [-1.0, 1.0]:
		b.cylinder(Vector3(side * 0.23, 0.49, 0.80), 0.115, 0.032, Kit.MAST, 0.0, across)
	b.cylinder(Vector3(0.34, 0.49, 0.80), 0.05, 0.04, Kit.MAST, 0.0, across)
	b.build(self, "LpgTank")


func _build_guard() -> void:
	var b := Kit.Builder.new()
	for x: float in [-0.48, 0.48]:
		for z: float in [-0.43, 0.52]:
			b.box(Vector3(x, 0.85, z), Vector3(0.07, 1.23, 0.07), Kit.MAST, Kit.MEDIUM)
	for z: float in [-0.47, 0.56]:
		b.box(Vector3(0, 1.46, z), Vector3(1.04, 0.07, 0.07), Kit.MAST, Kit.MEDIUM)
	for x: float in [-0.50, 0.50]:
		b.box(Vector3(x, 1.46, 0.045), Vector3(0.07, 0.07, 1.10), Kit.MAST, Kit.MEDIUM)
	for x: float in [-0.27, -0.09, 0.09, 0.27]:
		b.box(Vector3(x, 1.47, 0.045), Vector3(0.045, 0.045, 1.0), Kit.MAST, Kit.LIGHT)
	b.build(self, "Guard")


## The wheel axle is local Y.
func _tire(radius: float, width: float, hub_colour := Kit.MAST) -> Kit.Builder:
	var b := Kit.Builder.new()
	b.cylinder(Vector3.ZERO, radius, width, Kit.TIRE, Kit.LIGHT, Basis.IDENTITY, 24)
	b.cylinder(Vector3.ZERO, radius * 0.89, width + 0.004, Kit.TIRE.lightened(0.06), 0, Basis.IDENTITY, 24)
	b.cylinder(Vector3.ZERO, radius * 0.57, width + 0.018, hub_colour, Kit.LIGHT, Basis.IDENTITY, 18)
	b.cylinder(Vector3.ZERO, radius * 0.24, width + 0.04, Kit.STEEL, Kit.LIGHT, Basis.IDENTITY, 12)
	for face: float in [-1.0, 1.0]:
		for bolt: int in 5:
			var angle := TAU * bolt / 5.0
			var at := Vector3(cos(angle) * radius * 0.41, face * (width * 0.5 + 0.013), sin(angle) * radius * 0.41)
			b.cylinder(at, radius * 0.045, 0.012, Kit.STEEL, 0.0, Basis.IDENTITY, 6)
	return b
