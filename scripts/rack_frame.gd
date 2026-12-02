extends RigidBody3D

signal supports_broken(frame: RigidBody3D, feet: Array[CollisionShape3D], direction: Vector3)
signal struck(frame: RigidBody3D)

const UPRIGHT_FRICTION := 0.90
const COLLAPSED_FRICTION := 0.48
# One step's push per kg of frame that counts as a hard hit, about half of what breaks a support.
const STRIKE_PUSH := 0.08

var supports: Array[CollisionShape3D] = []
var fragments: Array[RigidBody3D] = []
var _failure_pending := false
var _damaged := false
var _revision := 0
var _stress := 0.0


func _ready() -> void:
	max_contacts_reported = 28


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _damaged or _failure_pending or freeze:
		return
	var lean := state.transform.basis.y
	if lean.y < 0.96:
		_queue_failure(state, lean.slide(Vector3.UP))
		return
	var push := Vector3.ZERO
	for index: int in state.get_contact_count():
		var load := state.get_contact_collider_object(index) as PhysicsBody3D
		if load == null or (load.collision_layer & 30) == 0:
			continue
		push += state.get_contact_impulse(index)
	push.y = 0.0
	if push.length() > mass * STRIKE_PUSH:
		struck.emit.call_deferred(self)
	# A hit or sustained shove can break a support. Small impulses decay between hits.
	_stress = maxf(0.0, _stress - mass * 2.5 * state.step) + push.length()
	if _stress > mass * 0.15:
		_queue_failure(state, push)


func _queue_failure(state: PhysicsDirectBodyState3D, direction: Vector3) -> void:
	_failure_pending = true
	_release_supports.call_deferred(state.transform.basis.inverse() * direction, _revision)


func _release_supports(approach: Vector3, revision: int) -> void:
	if revision != _revision:
		return
	_failure_pending = false
	_damaged = true
	physics_material_override.friction = COLLAPSED_FRICTION
	physics_material_override.rough = false
	var fallen: Array[CollisionShape3D] = []
	for foot: CollisionShape3D in supports:
		var toward := foot.position.x * approach.x if absf(approach.x) > absf(approach.z) else foot.position.z * approach.z
		if toward > 0.0:
			foot.disabled = true
			foot.hide()
			fallen.append(foot)
	supports_broken.emit(self, fallen, (global_basis * approach).slide(Vector3.UP).normalized())
	sleeping = false


func restore() -> void:
	_revision += 1
	_damaged = false
	_failure_pending = false
	_stress = 0.0
	physics_material_override.friction = UPRIGHT_FRICTION
	physics_material_override.rough = true
	for foot: CollisionShape3D in supports:
		foot.disabled = false
		foot.show()
	for piece: RigidBody3D in fragments:
		remove_child(piece)
		piece.queue_free()
	fragments.clear()
