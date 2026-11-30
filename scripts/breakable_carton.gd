extends RigidBody3D

signal impact_break(carton: RigidBody3D)

const BREAK_IMPULSE_PER_KG := 0.9

var fragments: Array[RigidBody3D] = []
var _break_pending := false
var _impulse_revision := 0


func _ready() -> void:
	max_contacts_reported = 6


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _break_pending or freeze or collision_layer == 0:
		return
	var impulse := 0.0
	for contact: int in state.get_contact_count():
		impulse += state.get_contact_impulse(contact).length()
	# Impact momentum per kg. A shelf holding the crate contributes only a small impulse.
	if impulse > mass * BREAK_IMPULSE_PER_KG:
		_break_pending = true
		_break_apart.call_deferred(_impulse_revision)


func _break_apart(revision: int) -> void:
	if revision != _impulse_revision:
		return
	_break_pending = false
	impact_break.emit(self)
	freeze = true
	collision_layer = 0
	collision_mask = 0
	$Carton.hide()


func restore() -> void:
	_impulse_revision += 1
	_break_pending = false
	for part: RigidBody3D in fragments:
		remove_child(part)
		part.queue_free()
	fragments.clear()
	$Carton.show()
