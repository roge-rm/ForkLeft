extends RigidBody3D

const WHEEL_RADIUS := 0.27
const SUSPENSION_LENGTH := 0.605
const REAR_STEER := 0.67
const FORWARD_SPEED := 5.0
const REVERSE_SPEED := 3.0
const PROFILES: Array[Dictionary] = [
	{
		"name": "Counterbalance", "capacity": 1100, "warehouse_load": 1050.0, "lift": 2.25, "steer": REAR_STEER,
		"mass": 2200.0, "centre": Vector3(0, -0.17, 0.18), "inertia": Vector3(760, 1120, 620),
		"track": 0.57, "wheelbase": 0.74, "mast_z": -1.02, "size": Vector3(1.04, 0.49, 1.94),
	},
	{
		"name": "Compact", "capacity": 700, "warehouse_load": 650.0, "lift": 1.46, "steer": 0.83,
		"mass": 1520.0, "centre": Vector3(0, -0.17, 0.11), "inertia": Vector3(560, 690, 420),
		"track": 0.53, "wheelbase": 0.61, "mast_z": -0.88, "size": Vector3(0.96, 0.49, 1.66),
	},
]

@export var controls_path := NodePath("../DriveInput")

@onready var controls = get_node(controls_path)
@onready var wheels: Node3D = $Wheels
@onready var mast = $MastMount

var profile_index := 0
var rear_angle := 0.0
var support_margin := 1.0
var tire_scrub := 0.0
var grounded := false
var _steer_limit := REAR_STEER


func apply_profile(index: int) -> void:
	if index == profile_index:
		return
	var spec := PROFILES[index]
	profile_index = index
	mass = spec.mass
	center_of_mass = spec.centre
	inertia = spec.inertia
	_steer_limit = spec.steer
	for wheel: Node3D in wheels.get_children():
		wheel.position.x = signf(wheel.position.x) * spec.track
		wheel.position.z = signf(wheel.position.z) * spec.wheelbase
	var collision: CollisionShape3D = $ChassisCollision
	var shape := BoxShape3D.new()
	shape.size = spec.size
	collision.shape = shape
	$TruckArt.scale = spec.size / (PROFILES[0].size as Vector3)
	mast.position.z = spec.mast_z
	mast.max_height = spec.lift


func _physics_process(delta: float) -> void:
	if freeze:
		return
	rear_angle = move_toward(rear_angle, controls.steer * _steer_limit, delta * 3.5)
	var space := get_world_3d().direct_space_state
	var total_support := 0.0
	var rear_support := 0.0
	var left_support := 0.0
	var scrub := 0.0
	for wheel: Node3D in wheels.get_children():
		var is_rear := wheel.position.z > 0.0
		var steer_angle := rear_angle if is_rear else 0.0
		wheel.rotation.y = steer_angle
		var origin := wheel.global_position
		var up := global_basis.y
		var ray := PhysicsRayQueryParameters3D.create(origin, origin - up * SUSPENSION_LENGTH, 1)
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or up.dot(hit.normal) < 0.35:
			wheel.get_child(0).position.y = WHEEL_RADIUS - SUSPENSION_LENGTH
			continue
		var contact: Vector3 = hit.position
		var normal: Vector3 = hit.normal
		var distance := origin.distance_to(contact)
		var arm := contact - global_position
		var velocity := linear_velocity + angular_velocity.cross(arm - global_basis * center_of_mass)
		var support := clampf((SUSPENSION_LENGTH - distance) * 80000.0 - velocity.dot(normal) * 5500.0, 0.0, 22000.0)
		wheel.get_child(0).position.y = WHEEL_RADIUS - distance
		var forward := (-wheel.global_basis.z).slide(normal).normalized()
		var sideways := forward.cross(normal)
		var speed := velocity.dot(forward)
		var lateral := -velocity.dot(sideways) * 3000.0
		var traction := -speed * 160.0
		if controls.brake:
			traction = -speed * 6200.0
		elif not is_rear and not is_zero_approx(controls.drive):
			var target: float = controls.drive * (FORWARD_SPEED if controls.drive > 0.0 else REVERSE_SPEED)
			traction = clampf((target - speed) * 2200.0, -5700.0, 5700.0)
		var tire := (forward * traction + sideways * lateral).limit_length(support * 0.95)
		apply_force(normal * support + tire, arm)
		total_support += support
		if is_rear:
			rear_support += support
		if wheel.position.x < 0:
			left_support += support
		if support > 0.0:
			scrub = maxf(scrub, absf(velocity.dot(sideways)))

	grounded = total_support > 1.0
	tire_scrub = scrub
	if grounded:
		var fore_aft := minf(rear_support, total_support - rear_support)
		var side_to_side := minf(left_support, total_support - left_support)
		# A near-empty axle or side leaves little support against a tip.
		support_margin = 2.0 * minf(fore_aft, side_to_side) / total_support
	else:
		support_margin = 0.0
