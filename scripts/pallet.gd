extends RigidBody3D

const SIZE := Vector3(1.10, 0.66, 0.90)
const SLOT_TOP := 0.165
const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")

var tine_contact := false
var tine_truck: RigidBody3D


func _ready() -> void:
	# Lengthwise runners leave two slots centred at x ±0.31 m.
	_box(Vector3(0.12, SLOT_TOP, SIZE.z), Vector3(0, SLOT_TOP * 0.5, 0))
	for side: float in [-1.0, 1.0]:
		_box(Vector3(0.10, SLOT_TOP, SIZE.z), Vector3(side * 0.5, SLOT_TOP * 0.5, 0))
	_box(Vector3(SIZE.x, 0.045, SIZE.z), Vector3(0, SLOT_TOP + 0.0225, 0))
	_box(Vector3(0.96, 0.45, 0.81), Vector3(0, 0.435, 0))
	var art := Kit.Builder.new()
	Pieces.pallet(art, Vector3.ZERO, SIZE, SLOT_TOP)
	Pieces.cartons(art, Vector3(0, SLOT_TOP + 0.045, 0), Vector2(0.96, 0.81), 0.45)
	art.build(self, "Art")


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	tine_contact = false
	tine_truck = null
	for i: int in state.get_contact_count():
		var body := state.get_contact_collider_object(i) as RigidBody3D
		if body == null or body.collision_layer != 2:
			continue
		var shape := state.get_contact_collider_shape(i)
		var owner := body.shape_owner_get_owner(body.shape_find_owner(shape))
		if owner != null and owner.has_meta("fork_tine"):
			tine_contact = true
			tine_truck = body
			return


func _box(dimensions: Vector3, centre: Vector3) -> void:
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collision.shape = shape
	collision.position = centre
	add_child(collision)
