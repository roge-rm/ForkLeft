extends RefCounted

const Pallet := preload("res://scripts/pallet.gd")
const BAY_HALF := Vector2(1.32, 1.10)
const SETTLE_TIME := 0.35


static func is_ready(pallet: Pallet, mast: Node3D, bay: Vector3, half := BAY_HALF) -> bool:
	return issue(pallet, mast, bay, half).is_empty()


## The same check drives payment, the withdrawal prompt and the highlighted bay edge.
static func issue(pallet: Pallet, mast: Node3D, bay: Vector3, half := BAY_HALF) -> String:
	if pallet.global_basis.y.y < 0.98:
		return "Level the load"
	var extent := pallet.load_footprint() * 0.5
	for x: float in [-extent.x, extent.x]:
		for z: float in [-extent.y, extent.y]:
			var corner := pallet.to_global(Vector3(x, 0, z)) - bay
			if absf(corner.x) > half.x:
				return "Right edge" if corner.x > 0.0 else "Left edge"
			if absf(corner.z) > half.y:
				return "Near edge" if corner.z > 0.0 else "Far edge"
	if absf(pallet.position.y - bay.y) > 0.045:
		return "Lower the load" if pallet.position.y > bay.y else "Raise the load"
	if not mast.pallet_is_clear(pallet):
		return "Unlock" if pallet.container_locked else "Back out"
	if pallet.linear_velocity.length() > 0.09 or pallet.angular_velocity.length() > 0.13:
		return "Settling"
	return ""


static func reset_body(body: RigidBody3D, location: Vector3, hold: bool, heading := 0.0) -> void:
	body.freeze = true
	body.global_transform = Transform3D(Basis(Vector3.UP, heading), location)
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.reset_physics_interpolation()
	body.freeze = hold
	if not hold:
		body.sleeping = false
