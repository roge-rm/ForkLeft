extends Node3D

signal view_changed(cab: bool)

const CHASE_OFFSET := Vector3(0, 2.6, 5.0)
const CHASE_TARGET := Vector3(0, 0.35, -1.2)
const CAB_OFFSET := Vector3(0, 1.25, -0.02)
const CAB_PITCH := -0.38
const CHASE_OBSTACLES := 1 | 8 | 32
const SNAP_BACK_DELAY := 2.0
const Truck := preload("res://scripts/truck.gd")
const Operator := preload("res://art/kit/operator_art.gd")

@onready var truck: RigidBody3D = $"../Truck"
@onready var mast = $"../Truck/MastMount"
@onready var controls = $"../DriveInput"
@onready var camera: Camera3D = $Camera3D

var in_cab := false
var yaw := 0.0
var pitch := 0.0
var _snap_origin := Vector2.INF
var _snap_remaining := 0.0


func _ready() -> void:
	controls.camera_toggle.connect(_toggle_camera)
	controls.look_drag_started.connect(_hold_snap_back)
	controls.look_drag.connect(_drag_camera)
	controls.look_drag_ended.connect(_schedule_snap_back)
	controls.look_snap_cancelled.connect(_cancel_snap_back)
	controls.look_straight.connect(_look_straight)


func _process(delta: float) -> void:
	if _snap_remaining > 0.0:
		_snap_remaining = maxf(0.0, _snap_remaining - delta)
		if _snap_remaining == 0.0:
			yaw = _snap_origin.x
			pitch = _snap_origin.y
			_cancel_snap_back()
	var heading := truck.global_basis.z
	var orientation := Basis(Vector3.UP, atan2(heading.x, heading.z))
	var side := Basis(Vector3.UP, yaw + (PI if controls.looking_back else 0.0))
	var orbit := orientation * side
	var angle := Basis(Vector3.RIGHT, pitch)
	if in_cab:
		camera.global_position = truck.to_global(CAB_OFFSET)
		camera.global_basis = truck.global_basis.orthonormalized() * side * angle
		_project_fork_cues()
		return

	var target := truck.global_position + orbit * CHASE_TARGET
	var chase := CHASE_OFFSET
	if truck.profile_index == Truck.STARTER:
		chase *= Vector3(1, 0.88, 0.83)
	var offset := truck.global_position + orbit * angle * chase
	var ray := PhysicsRayQueryParameters3D.create(target, offset, CHASE_OBSTACLES)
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
			if camera.is_position_in_frustum(tip):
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
	camera.set_cull_mask_value(Operator.HEAD_LAYER, not cab)
	controls.cab_view = in_cab
	controls.queue_redraw()
	_look_straight()
	view_changed.emit(cab)


func _look_straight() -> void:
	_cancel_snap_back()
	yaw = 0.0
	pitch = CAB_PITCH if in_cab and not controls.looking_back else 0.0


func _drag_camera(motion: Vector2) -> void:
	if motion == Vector2.ZERO:
		return
	if controls.snap_back and _snap_origin == Vector2.INF:
		_snap_origin = Vector2(yaw, pitch)
	yaw = wrapf(yaw - motion.x * 0.012, -PI, PI)
	pitch = clampf(pitch - motion.y * 0.009, -0.5, 0.4)


func _hold_snap_back() -> void:
	_snap_remaining = 0.0


func _schedule_snap_back() -> void:
	if _snap_origin != Vector2.INF:
		_snap_remaining = SNAP_BACK_DELAY


func _cancel_snap_back() -> void:
	_snap_origin = Vector2.INF
	_snap_remaining = 0.0
