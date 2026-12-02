extends Node3D

const Kit := preload("res://art/kit/service_kit.gd")
const Pallet := preload("res://scripts/pallet.gd")
const ModelParts := preload("res://art/kit/model_parts.gd")
const HANDLER_MODEL := preload("res://art/models/container_handler.glb")

const OFFSET := Vector3(0, 0, -1.39)
const CORNER_X := Pallet.CONTAINER_CORNERS.x
const CORNER_Z := Pallet.CONTAINER_CORNERS.y
const ALIGN_X := 0.17
const ALIGN_Z := 0.13
const ALIGN_Y := 0.14
const ALIGN_ANGLE := 0.055
const STOP_SPEED := 0.25
const SPRING := 270000.0
const DAMPING := 42000.0
const LOCK_COLOUR := Color("71bd74")

var load_body: Pallet
var candidate: Pallet
var notice := ""
var _notice_time := 0.0
var _opposite := false
var _last_anchor := Vector3.INF
var _anchor_velocity := Vector3.ZERO
var _pins: Array[Node3D] = []
var _lights: Array[MeshInstance3D] = []
var _truck: RigidBody3D


func _ready() -> void:
	ModelParts.new(HANDLER_MODEL).part(self, "Spreader", "Beam")
	for x: float in [-CORNER_X, CORNER_X]:
		for z: float in [-CORNER_Z, CORNER_Z]:
			var pin := Kit.Builder.new()
			pin.box(Vector3(0, -0.025, 0), Vector3(0.16, 0.045, 0.078), Kit.TIP)
			var holder := pin.build(self, "Twistlock")
			holder.position = Vector3(x, 0, z)
			_pins.append(holder)
			var lamp := MeshInstance3D.new()
			lamp.mesh = Kit.bevel_box_mesh(Vector3(0.14, 0.08, 0.062), 0.012)
			lamp.material_override = Kit.material(Kit.TIP)
			lamp.position = Vector3(x, 0.16, z + 0.108 * signf(z))
			add_child(lamp)
			_lights.append(lamp)


func connect_truck(truck: RigidBody3D) -> void:
	_truck = truck


func reset() -> void:
	_release()
	candidate = null
	notice = ""
	_notice_time = 0.0
	_last_anchor = Vector3.INF
	_anchor_velocity = Vector3.ZERO


func update(delta: float, requested: bool) -> void:
	if _notice_time > 0:
		_notice_time -= delta
	var anchor := global_position
	_anchor_velocity = Vector3.ZERO if _last_anchor == Vector3.INF else (anchor - _last_anchor) / delta
	_last_anchor = anchor
	candidate = null
	if not is_instance_valid(load_body):
		load_body = null
		if _truck.linear_velocity.length() < STOP_SPEED:
			for body: Node in get_tree().get_nodes_in_group("empty_containers"):
				if _fits(body as Pallet):
					candidate = body
					break
	if requested:
		if candidate != null:
			load_body = candidate
			load_body.container_locked = true
			load_body.sleeping = false
			load_body.add_collision_exception_with(_truck)
			_opposite = global_basis.z.dot(load_body.global_basis.z) < 0.0
			_set_pins(true)
			_show_notice("Locks engaged")
		elif load_body != null:
			if _can_release():
				_release()
				_show_notice("Locks open")
			else:
				_show_notice("Set container fully down")
		else:
			_show_notice("Align all four locks")
	if load_body != null:
		_hold_load()


func status() -> String:
	if _notice_time > 0:
		return notice
	if load_body != null:
		return "Locked"
	return "Ready to lock" if candidate != null else "Locks open"


func _fits(body: Pallet) -> bool:
	if body == null or body.freeze or body.cargo_damaged or body.container_locked 			or body.linear_velocity.length() > STOP_SPEED:
		return false
	if body.get_world_3d() != get_world_3d() or global_basis.y.dot(body.global_basis.y) <= cos(ALIGN_ANGLE):
		return false
	var facing := global_basis.z.dot(body.global_basis.z)
	if absf(facing) <= cos(ALIGN_ANGLE):
		return false
	for x: float in [-CORNER_X, CORNER_X]:
		for z: float in [-CORNER_Z, CORNER_Z]:
			var box_corner := Vector3(x * signf(facing), Pallet.CONTAINER_SIZE.y, z * signf(facing))
			var offset := to_local(body.to_global(box_corner)) - Vector3(x, 0, z)
			if absf(offset.x) >= ALIGN_X or absf(offset.y) >= ALIGN_Y or absf(offset.z) >= ALIGN_Z:
				return false
	return true


func _can_release() -> bool:
	if load_body.linear_velocity.length() > STOP_SPEED or _truck.linear_velocity.length() > STOP_SPEED 			or load_body.angular_velocity.length() > 0.2:
		return false
	var space := get_world_3d().direct_space_state
	for x: float in [-CORNER_X, CORNER_X]:
		for z: float in [-CORNER_Z, CORNER_Z]:
			var at := load_body.to_global(Vector3(x, 0, z))
			var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.07,
				at - Vector3.UP * 0.045, 5, [load_body.get_rid(), _truck.get_rid()])
			var hit := space.intersect_ray(query)
			if hit.is_empty() or hit.normal.y < 0.94:
				return false
	return true


func _hold_load() -> void:
	var desired_basis := global_basis.rotated(global_basis.y, PI) if _opposite else global_basis
	var desired_centre := global_position - desired_basis.y * Pallet.CONTAINER_SIZE.y * 0.5
	var at := load_body.to_global(Vector3.UP * Pallet.CONTAINER_SIZE.y * 0.5)
	var offset := desired_centre - at
	var force := (offset * SPRING + (_anchor_velocity - load_body.linear_velocity) * DAMPING).limit_length(125000.0)
	var rotation_error := desired_basis.get_rotation_quaternion() * load_body.global_basis.get_rotation_quaternion().inverse()
	if rotation_error.w < 0.0:
		rotation_error = -rotation_error
	var axis := Vector3(rotation_error.x, rotation_error.y, rotation_error.z)
	var torque := (axis * 720000.0 - load_body.angular_velocity * 37000.0).limit_length(115000.0)
	load_body.apply_central_force(force)
	load_body.apply_torque(torque)
	_truck.apply_force(-force, at - _truck.global_position)
	_truck.apply_torque(-torque)


func _release() -> void:
	if is_instance_valid(load_body):
		load_body.remove_collision_exception_with(_truck)
		load_body.container_locked = false
	load_body = null
	_set_pins(false)


func _set_pins(locked: bool) -> void:
	for index: int in _pins.size():
		_pins[index].rotation.y = PI * 0.5 if locked else 0.0
		_lights[index].material_override = Kit.material(LOCK_COLOUR if locked else Kit.TIP)


func _show_notice(message: String) -> void:
	notice = message
	_notice_time = 1.7
