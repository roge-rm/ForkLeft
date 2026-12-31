extends Node3D

signal view_changed(cab: bool)

const CHASE_OFFSET := Vector3(0, 2.6, 5.0)
const CHASE_TARGET := Vector3(0, 0.35, -1.2)
const CAB_OFFSET := Vector3(0, 1.25, -0.02)
const CAB_PITCH := -0.38
const REACH_CAB_OFFSET := Vector3(-0.22, 1.18, 0.70)
const REACH_CAB_MIN_PITCH := -0.65
const REACH_CAB_MAX_PITCH := 1.40
const CHASE_OBSTACLES := 1 | 8 | 32
const SNAP_BACK_DELAY := 2.0
const RETURN_TIME := 0.36
const Contracts := preload("res://scripts/contracts.gd")
const Truck := preload("res://scripts/truck.gd")
const StandUpArt := preload("res://art/kit/stand_up_truck.gd")
const Operator := preload("res://art/kit/operator_art.gd")

@onready var truck: RigidBody3D = $"../Truck"
@onready var mast = $"../Truck/MastMount"
@onready var controls = $"../DriveInput"
@onready var camera: Camera3D = $Camera3D

var in_cab := false
var check_in_desk := Contracts.DOCK_DESK
var operator_off_truck := false:
	set(value):
		operator_off_truck = value
		camera.set_cull_mask_value(Operator.HEAD_LAYER, not in_cab or value)
var yaw := 0.0
var pitch := 0.0
var _snap_origin := Vector2.INF
var _snap_remaining := 0.0
var _placing := false
var _return_start := Vector2.INF


func _ready() -> void:
	controls.camera_toggle.connect(_toggle_camera)
	controls.look_drag_started.connect(_hold_snap_back)
	controls.look_drag.connect(_drag_camera)
	controls.look_drag_ended.connect(_schedule_snap_back)
	controls.look_snap_cancelled.connect(_cancel_snap_back)
	controls.look_straight.connect(_look_straight)


func _process(delta: float) -> void:
	if operator_off_truck:
		var desk := check_in_desk
		camera.look_at_from_position(desk + Vector3(1.68, 2.35, -3.42), desk + Vector3(0, 0.94, -1.12))
		return
	_update_snap(delta)
	var heading := truck.global_basis.z
	var reach_truck: bool = truck.profile_index == Truck.REACH
	var orientation := Basis(Vector3.UP, atan2(heading.x, heading.z))
	var side := Basis(Vector3.UP, yaw + (PI if controls.looking_back else 0.0))
	var orbit := orientation * side
	if in_cab and not operator_off_truck:
		var cab_pitch := pitch
		var eye := _reach_eye() if reach_truck else CAB_OFFSET
		if not reach_truck:
			eye += Truck.PROFILES[truck.profile_index].get("cab_offset", Vector3.ZERO)
		if truck.profile_index == Truck.STAND_UP:
			eye = StandUpArt.EYE
		if truck.profile_index == Truck.HANDLER and not controls.looking_back:
			var forward := _forward_facing_weight()
			var raised := smoothstep(2.0, 5.35, mast.height)
			# Lean towards the windscreen to see the spreader past the roof.
			eye.z -= 0.54 * raised * forward
			var lift_pitch := atan2(mast.height - 2.0, 4.6) * 0.68 + 0.18 * raised
			cab_pitch = clampf(pitch + lift_pitch * forward, -0.45, 1.06)
		if reach_truck and not controls.looking_back:
			cab_pitch = clampf(pitch + _reach_pitch_offset(eye), REACH_CAB_MIN_PITCH, REACH_CAB_MAX_PITCH)
		camera.global_position = truck.to_global(eye)
		camera.global_basis = truck.global_basis.orthonormalized() * side * Basis(Vector3.RIGHT, cab_pitch)
		_project_fork_cues()
		return

	var target := truck.global_position + orbit * CHASE_TARGET
	var chase := CHASE_OFFSET
	if truck.profile_index == Truck.STARTER:
		chase *= Vector3(1, 0.88, 0.83)
	if truck.profile_index == Truck.STAND_UP:
		chase *= Vector3(1, 0.76, 0.64)
	if truck.profile_index == Truck.ROUGH_HEAVY:
		chase *= Vector3(1, 1.09, 1.16)
	if truck.profile_index == Truck.INDUSTRIAL:
		chase = Vector3(0, 3.7, 7.1)
		target += orbit * Vector3(0, 0.3, -0.65)
	elif truck.profile_index == Truck.HANDLER:
		chase = Vector3(0, 5.5, 9.6)
		target += orbit * Vector3(0, 0.8, -1.8)
		if not controls.looking_back:
			var rise := maxf(0.0, mast.height - 2.0)
			target.y += rise * 0.60
			chase.y += rise * 0.50
	if reach_truck and not controls.looking_back:
		var raised := maxf(0.0, mast.height - 0.9) * 0.58 * _forward_facing_weight()
		target.y += raised
		chase.y += raised * 0.48
	if controls.handling.elevated:
		chase.y += 1.6
		chase.x += 3.6 if truck.profile_index == Truck.HANDLER else 2.3
		chase.z *= 1.12
		if not controls.looking_back:
			target += orbit * Vector3.FORWARD * (1.25 if truck.profile_index == Truck.HANDLER else 0.45)
	var angle := Basis(Vector3.RIGHT, pitch)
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
	if controls.handling.guides:
		_project_fork_cues()


func _reach_eye() -> Vector3:
	var eye := REACH_CAB_OFFSET
	var operator := truck.get_node_or_null("TruckArt/Operator") as Operator
	if operator != null and operator.body_index() == 1:
		eye.y = 1.13
	# Lean toward the mast to see past the front edge of the overhead guard.
	if not controls.looking_back:
		eye.z -= 0.27 * smoothstep(1.5, 3.5, mast.height) * _forward_facing_weight()
	return eye


func _reach_pitch_offset(eye: Vector3) -> float:
	var tips: PackedVector3Array = mast.tine_tips()
	var centre := truck.to_local((tips[0] + tips[1]) * 0.5) - eye
	return (atan2(centre.y, Vector2(centre.x, centre.z).length()) - CAB_PITCH) * _forward_facing_weight()


func _forward_facing_weight() -> float:
	return smoothstep(0.05, 0.80, cos(yaw))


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
	camera.set_cull_mask_value(Operator.HEAD_LAYER, not cab or operator_off_truck)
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
	if in_cab and truck.profile_index == Truck.REACH and not controls.looking_back:
		var offset := _reach_pitch_offset(_reach_eye())
		pitch = clampf(pitch - motion.y * 0.009, REACH_CAB_MIN_PITCH - offset, REACH_CAB_MAX_PITCH - offset)
	else:
		pitch = clampf(pitch - motion.y * 0.009, -0.5, 0.4)


func _update_snap(delta: float) -> void:
	if _snap_origin == Vector2.INF:
		return
	if controls.lift or controls.tilt or controls.fork_shift or controls.fork_spread or controls.reach:
		_placing = true
	if _snap_remaining <= 0.0 or (_placing and truck.linear_velocity.length_squared() < 0.45 * 0.45):
		return
	_snap_remaining = maxf(0.0, _snap_remaining - delta)
	if _snap_remaining >= RETURN_TIME:
		return
	if _return_start == Vector2.INF:
		_return_start = Vector2(yaw, pitch)
	var weight := smoothstep(0.0, RETURN_TIME, RETURN_TIME - _snap_remaining)
	yaw = lerp_angle(_return_start.x, _snap_origin.x, weight)
	pitch = lerpf(_return_start.y, _snap_origin.y, weight)
	if _snap_remaining == 0.0:
		_cancel_snap_back()


func _hold_snap_back() -> void:
	_return_start = Vector2.INF
	_snap_remaining = 0.0


func _schedule_snap_back() -> void:
	if _snap_origin != Vector2.INF:
		_snap_remaining = SNAP_BACK_DELAY + RETURN_TIME


func _cancel_snap_back() -> void:
	_placing = false
	_return_start = Vector2.INF
	_snap_origin = Vector2.INF
	_snap_remaining = 0.0
