extends Node3D

signal view_changed(cab: bool)

const CHASE_OFFSET := Vector3(0, 2.6, 5.0)
const CHASE_TARGET := Vector3(0, 0.35, -1.2)
const CAB_OFFSET := Vector3(0, 1.25, -0.02)
const CAB_PITCH := -0.38

@onready var truck: RigidBody3D = $"../Truck"
@onready var mast = $"../Truck/MastMount"
@onready var controls = $"../DriveInput"
@onready var camera: Camera3D = $Camera3D

var in_cab := false
var yaw := 0.0
var pitch := 0.0


func _ready() -> void:
	controls.camera_toggle.connect(_toggle_camera)
	controls.look_drag.connect(_drag_camera)


func _process(_delta: float) -> void:
	var heading := truck.global_basis.z
	var orientation := Basis(Vector3.UP, atan2(heading.x, heading.z))
	var orbit := orientation * Basis(Vector3.UP, PI if controls.looking_back else yaw)
	var angle := Basis(Vector3.RIGHT, 0.0 if controls.looking_back else pitch)
	if in_cab:
		camera.global_position = truck.to_global(CAB_OFFSET)
		camera.global_basis = orbit * angle
		_project_fork_cues()
		return

	var target := truck.global_position + orbit * CHASE_TARGET
	var offset := truck.global_position + orbit * angle * CHASE_OFFSET
	var ray := PhysicsRayQueryParameters3D.create(target, offset, 9)
	ray.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		var contact: Vector3 = hit.position
		offset = contact.move_toward(target, 0.15)
		if offset.distance_to(target) < 0.3:
			offset = truck.global_position + Vector3.UP * 2.0 + orbit.z * 0.5
	camera.look_at_from_position(offset, target)


func _project_fork_cues() -> void:
	var cues := PackedVector2Array()
	if not controls.looking_back:
		for tip: Vector3 in mast.tine_tips():
			if not camera.is_position_behind(tip):
				cues.append(camera.unproject_position(tip))
	if cues != controls.fork_cues:
		controls.fork_cues = cues
		controls.queue_redraw()


func _toggle_camera() -> void:
	set_cab_view(not in_cab)


func set_cab_view(cab: bool) -> void:
	if cab == in_cab:
		return
	in_cab = cab
	controls.cab_view = in_cab
	controls.queue_redraw()
	yaw = 0.0
	pitch = CAB_PITCH if in_cab else 0.0
	view_changed.emit(cab)


func _drag_camera(motion: Vector2) -> void:
	yaw = wrapf(yaw - motion.x * 0.012, -PI, PI)
	pitch = clampf(pitch - motion.y * 0.009, -0.5, 0.4)
