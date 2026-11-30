extends AnimatableBody3D

const Kit := preload("res://art/kit/service_kit.gd")
const LAYER := 8
const SPEED := 2.0
const PAUSE_TIME := 1.2
const WIDTH := 1.03
const LENGTH := 2.42
const START_X := 22.0
const END_X := 38.0
const CROSS_Z := -0.65

var _direction := 1.0
var _wait := PAUSE_TIME
var _running := false
var _beacon: MeshInstance3D


func _ready() -> void:
	sync_to_physics = false
	collision_layer = LAYER
	collision_mask = 6
	var shape := BoxShape3D.new()
	shape.size = Vector3(LENGTH, 0.65, WIDTH)
	var body := CollisionShape3D.new()
	body.shape = shape
	body.position.y = 0.45
	add_child(body)
	var art := Kit.Builder.new()
	art.box(Vector3(0, 0.37, 0), Vector3(LENGTH, 0.46, WIDTH), Kit.INK, Kit.MEDIUM)
	art.box(Vector3(0, 0.65, 0), Vector3(1.45, 0.09, 0.94), Kit.IVORY, Kit.LIGHT)
	art.box(Vector3(-0.37, 0.84, 0), Vector3(0.55, 0.30, 0.85), Kit.ENAMEL, Kit.MEDIUM)
	for x: float in [-0.77, 0.77]:
		for z: float in [-0.39, 0.39]:
			art.cylinder(Vector3(x, 0.25, z), 0.23, 0.24, Kit.TIRE, Kit.LIGHT, Basis(Vector3.RIGHT, PI * 0.5))
	for end: float in [-1.0, 1.0]:
		art.box(Vector3(end * 1.20, 0.43, 0), Vector3(0.04, 0.13, 0.94), Kit.ENAMEL)
		for x: float in [-0.37, 0.37]:
			art.box(Vector3(end * 1.22, 0.48, x), Vector3(0.02, 0.10, 0.13), Kit.IVORY)
	art.build(self, "UtilityShuttle")
	_beacon = MeshInstance3D.new()
	var lamp := CylinderMesh.new()
	lamp.top_radius = 0.09
	lamp.bottom_radius = 0.105
	lamp.height = 0.10
	var lens := StandardMaterial3D.new()
	lens.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lens.albedo_color = Color(1, 0.47, 0.07)
	lamp.material = lens
	_beacon.mesh = lamp
	_beacon.position = Vector3(-0.37, 1.04, 0)
	add_child(_beacon)
	reset(false)


func reset(active: bool) -> void:
	_running = active
	_direction = 1.0
	_wait = PAUSE_TIME
	position = Vector3(START_X, 0, CROSS_Z)
	reset_physics_interpolation()
	_beacon.visible = active
	set_physics_process(active)


func halt() -> void:
	_running = false
	set_physics_process(false)


func blocks(lane_x: float, horizon := 0.7) -> bool:
	var distance := lane_x - position.x
	var envelope := LENGTH * 0.5 + 0.75
	if absf(distance) <= envelope:
		return true
	return _running and distance * _direction > 0.0 and absf(distance) < envelope + SPEED * horizon


func warning_at(truck_position: Vector3) -> bool:
	var distance := absf(truck_position.z - CROSS_Z)
	return distance > 1.35 and distance < 3.2 and blocks(truck_position.x, 1.0)


func contract_warning_at(truck_position: Vector3, truck_velocity: Vector3) -> bool:
	var gap := truck_position.z - CROSS_Z
	# Allow room for projecting forks and a loaded truck to clear the crossing.
	return absf(gap) >= 2.6 and absf(gap) < 4.3 \
		and truck_velocity.z * signf(gap) < 0.12 and contract_blocks(truck_position.x)



func contract_blocks(lane_x: float) -> bool:
	const CLEARANCE_TIME := 4.6
	if blocks(lane_x, CLEARANCE_TIME):
		return true
	if not _running:
		return false
	# The shuttle can turn back before a loaded truck clears the short end of the yard.
	var end := END_X if _direction > 0.0 else START_X
	var to_turn := maxf(_wait, 0.0) + absf(end - position.x) / SPEED
	var return_distance := maxf(absf(lane_x - end) - LENGTH * 0.5 - 0.75, 0.0)
	return to_turn + PAUSE_TIME + return_distance / SPEED < CLEARANCE_TIME


func _physics_process(delta: float) -> void:
	_wait -= delta
	_beacon.visible = _wait < 0.0 and fmod(absf(_wait), 0.55) < 0.36
	if _wait > 0.0:
		return
	var end := END_X if _direction > 0.0 else START_X
	position.x = move_toward(position.x, end, SPEED * delta)
	if is_equal_approx(position.x, end):
		_direction = -_direction
		_wait = PAUSE_TIME
