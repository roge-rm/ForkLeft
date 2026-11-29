extends Node3D
## Wayfinding body for the counterbalance truck. Sits under the Truck body and builds the
## glossy enamel body, cream counterweight cap, dark grey guard, seat, dash and tires.
## Visual only: the chassis collision and wheel rays stay in main.tscn and truck.gd.

const Kit := preload("res://art/kit/service_kit.gd")

@export var wheels_path := NodePath("../Wheels")
## Body and counterweight cap colours. The rival sets these before the truck enters the tree.
@export var enamel := Kit.ENAMEL
@export var cap := Kit.ENAMEL_CREAM


func _ready() -> void:
	_build_body()
	_build_guard()
	# truck.gd moves each wheel's first child, so the art goes inside the Tire nodes.
	var art: Node3D = null
	for wheel: Node3D in get_node(wheels_path).get_children():
		var tire := wheel.get_child(0) as MeshInstance3D
		tire.mesh = null
		if art == null:
			art = _tire().build(tire, "TireArt")
		else:
			tire.add_child(art.duplicate())


func _build_body() -> void:
	var b := Kit.Builder.new()
	var body := Kit.HEAVY
	# Lower body narrows between the wheels, the deck above runs full width.
	b.box(Vector3(0, -0.02, -0.125), Vector3(0.86, 0.36, 1.65), enamel, body)
	b.box(Vector3(0, 0.22, -0.125), Vector3(1.04, 0.12, 1.65), enamel, body)
	# Counterweight in enamel with a rounded cream cap on top.
	b.box(Vector3(0, -0.025, 0.83), Vector3(0.86, 0.37, 0.32), enamel, body)
	b.box(Vector3(0, 0.235, 0.75), Vector3(1.04, 0.15, 0.16), enamel, body)
	b.box(Vector3(0, 0.235, 0.83), Vector3(0.72, 0.15, 0.32), enamel, body)
	for side: float in [-1.0, 1.0]:
		b.cylinder(Vector3(side * 0.36, 0.235, 0.83), 0.16, 0.15, enamel)
		b.cylinder(Vector3(side * 0.36, 0.35, 0.83), 0.165, 0.09, cap)
		# Tail lamps, front fenders over the drive wheels and side steps.
		b.box(Vector3(side * 0.36, 0.20, 0.995), Vector3(0.09, 0.05, 0.012), Kit.TIP)
		b.box(Vector3(side * 0.57, 0.18, -0.74), Vector3(0.30, 0.04, 0.62), enamel, Kit.MEDIUM)
		b.box(Vector3(side * 0.47, -0.08, -0.27), Vector3(0.10, 0.03, 0.30), Kit.MAST, Kit.LIGHT)
	b.box(Vector3(0, 0.35, 0.83), Vector3(0.72, 0.09, 0.33), cap, Kit.MEDIUM)
	b.box(Vector3(0, 0.35, 0.75), Vector3(1.05, 0.09, 0.17), cap, Kit.MEDIUM)
	# Grille slot and tow pin on the counterweight.
	b.box(Vector3(0, 0.06, 0.995), Vector3(0.36, 0.07, 0.02), Kit.MAST, Kit.LIGHT)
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


## Tire with dark hub, axis along local Y to match the Tire nodes in main.tscn.
func _tire() -> Kit.Builder:
	var b := Kit.Builder.new()
	b.cylinder(Vector3.ZERO, 0.27, 0.24, Kit.TIRE, 0.0, Basis.IDENTITY, 20)
	b.cylinder(Vector3.ZERO, 0.24, 0.244, Kit.TIRE.lightened(0.06), 0.0, Basis.IDENTITY, 20)
	b.cylinder(Vector3.ZERO, 0.15, 0.252, Kit.MAST, 0.0, Basis.IDENTITY, 14)
	b.cylinder(Vector3.ZERO, 0.06, 0.264, Kit.STEEL, 0.0, Basis.IDENTITY, 10)
	return b
