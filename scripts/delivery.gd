extends RefCounted

const Pallet := preload("res://scripts/pallet.gd")
const BAY_HALF := Vector2(1.32, 1.10)
const SETTLE_TIME := 0.35


static func is_ready(pallet: RigidBody3D, mast: Node3D, bay: Vector3, half := BAY_HALF) -> bool:
	if absf(pallet.position.y - bay.y) > 0.045 or pallet.global_basis.y.y < 0.98:
		return false
	if pallet.linear_velocity.length() > 0.09 or pallet.angular_velocity.length() > 0.13:
		return false
	for x: float in [-Pallet.SIZE.x * 0.5, Pallet.SIZE.x * 0.5]:
		for z: float in [-Pallet.SIZE.z * 0.5, Pallet.SIZE.z * 0.5]:
			var corner := pallet.to_global(Vector3(x, 0, z)) - bay
			if absf(corner.x) > half.x or absf(corner.z) > half.y:
				return false
	return mast.pallet_is_clear(pallet)


static func reset_body(body: RigidBody3D, location: Vector3, hold: bool, heading := 0.0) -> void:
	body.freeze = true
	body.global_transform = Transform3D(Basis(Vector3.UP, heading), location)
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.reset_physics_interpolation()
	body.freeze = hold
	if not hold:
		body.sleeping = false
