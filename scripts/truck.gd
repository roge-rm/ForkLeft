extends RigidBody3D

signal fork_struck(at: Vector3, strength: float)

const RackFrame := preload("res://scripts/rack_frame.gd")

const COMPACT := 1
const STARTER := 2
const STARTER_FRONT_RADIUS := 0.192
const STARTER_REAR_RADIUS := 0.143
const STARTER_FRONT_WIDTH := 0.137
const STARTER_REAR_WIDTH := 0.126
const FRONT_WHEEL_RADIUS := 0.28
const REAR_WHEEL_RADIUS := 0.21
const FRONT_WHEEL_WIDTH := 0.235
const REAR_WHEEL_WIDTH := 0.165
const SUSPENSION_LENGTH := 0.605
const REAR_AXLE_TRAVEL := deg_to_rad(8.0)
const REAR_AXLE_STOP_RANGE := deg_to_rad(2.0)
const REAR_AXLE_PROBE_MARGIN := 0.2
const REAR_STEER := 0.78
const STEER_RATE := 9.0
# Tire damping in newtons per metre per second of slip or rolling speed.
const LATERAL_DAMPING := 5600.0
const CRAWL_LATERAL_DAMPING := 12500.0
const ROLLING_DAMPING := 160.0
const BRAKE_DAMPING := 6200.0
const DRIVE_DAMPING := 2200.0
const CRAWL_DRIVE_DAMPING := 6000.0
const MAX_DRIVE_FORCE := 5700.0
const RELEASE_BLEND_SPEED := 0.45
const CRAWL_SPEED := 0.55
const NORMAL_DRIVE_SPEED := 0.90
const FORWARD_SPEED := 5.0
const REVERSE_SPEED := 3.0
const GUARD_SIZE := Vector3(1.07, 0.07, 1.10)
const GUARD_CENTRE := Vector3(0, 1.46, 0.045)
const PROFILES: Array[Dictionary] = [
	{
		"name": "Counterbalance", "capacity": 1100, "warehouse_load": 1050.0, "lift": 2.25, "steer": REAR_STEER,
		"mass": 2200.0, "centre": Vector3(0, -0.17, 0.18), "inertia": Vector3(760, 810, 620),
		"track": 0.57, "wheelbase": 0.74, "mast_z": -1.02, "size": Vector3(1.04, 0.49, 1.94),
		"release_drag": 1450.0, "release_force": 700.0,
	},
	{
		"name": "Compact", "capacity": 700, "warehouse_load": 650.0, "lift": 1.46, "steer": 0.94,
		"fork_shift": 0.22, "fork_spacing": Vector2(0.17, 0.42),
		"electric": true,
		"mass": 1520.0, "centre": Vector3(0, -0.17, 0.11), "inertia": Vector3(560, 490, 420),
		"track": 0.53, "wheelbase": 0.61, "mast_z": -0.88, "size": Vector3(0.96, 0.49, 1.66),
		"release_drag": 1200.0, "release_force": 900.0,
	},
	{
		"name": "Mini Electric", "capacity": 600, "warehouse_load": 480.0, "lift": 1.68, "steer": 1.05,
		"mass": 1260.0, "centre": Vector3(0, -0.18, 0.10), "inertia": Vector3(290, 220, 245),
		"track": 0.379, "wheelbase": 0.49, "mast_z": -0.65, "size": Vector3(0.66, 0.34, 1.28),
		"release_drag": 1150.0, "release_force": 660.0, "forward_speed": 3.2, "reverse_speed": 2.3,
		"drive_force": 2750.0, "drive_damping": 4000.0, "guard_size": Vector3(0.804, 0.07, 1.04),
		"electric": true,
		"guard_centre": Vector3(0, 1.44, -0.02),
	},
]

@export var controls_path := NodePath("../DriveInput")

@onready var controls = get_node(controls_path)
@onready var wheels: Node3D = $Wheels
@onready var _rear_left: Node3D = $Wheels/RearLeft
@onready var _rear_right: Node3D = $Wheels/RearRight
@onready var mast = $MastMount

var profile_index := 0
var rear_angle := 0.0
var rear_axle_roll := 0.0
var support_margin := 1.0
var tire_scrub := 0.0
var drive_effort := 0.0
var grounded := false
var _steer_limit := REAR_STEER


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var strength := 0.0
	var at := Vector3.ZERO
	for index: int in state.get_contact_count():
		var body := state.get_contact_collider_object(index) as PhysicsBody3D
		if body == null or (not body is RackFrame and not body.has_meta("steel_contact")):
			continue
		var shape := state.get_contact_local_shape(index)
		var owner := shape_owner_get_owner(shape_find_owner(shape))
		if owner == null or not owner.has_meta("fork_tine"):
			continue
		var hit := state.get_contact_impulse(index).length()
		if hit > strength:
			strength = hit
			at = state.get_contact_local_position(index)
	if strength > 15.0:
		fork_struck.emit.call_deferred(at, clampf(strength / 180.0, 0.15, 1.0))


func apply_profile(index: int) -> void:
	if index == profile_index:
		return
	var spec := PROFILES[index]
	profile_index = index
	mass = spec.mass
	center_of_mass = spec.centre
	inertia = spec.inertia
	_steer_limit = spec.steer
	var three_wheel := index == STARTER
	$Wheels/FrontLeft.position = Vector3(-spec.track, 0.13, -spec.wheelbase)
	$Wheels/FrontRight.position = Vector3(spec.track, 0.13, -spec.wheelbase)
	_rear_left.position = Vector3(0.0 if three_wheel else -spec.track, 0.13, spec.wheelbase)
	_rear_right.position = Vector3(spec.track, 0.13, spec.wheelbase)
	_rear_right.visible = not three_wheel
	rear_axle_roll = 0.0
	var collision: CollisionShape3D = $ChassisCollision
	var shape := BoxShape3D.new()
	shape.size = spec.size
	collision.shape = shape
	var art_scale: Vector3 = spec.size / (PROFILES[0].size as Vector3)
	$TruckArt.configure_profile(index, art_scale)
	var guard := BoxShape3D.new()
	guard.size = spec.get("guard_size", GUARD_SIZE * art_scale)
	$OverheadGuard.shape = guard
	$OverheadGuard.position = spec.get("guard_centre", GUARD_CENTRE * art_scale)
	mast.position.z = spec.mast_z
	mast.max_height = spec.lift
	mast.set_compact_art(index == COMPACT)
	mast.configure_attachment(spec.get("fork_shift", 0.0), spec.get("fork_spacing", mast.FIXED_SPACING))


func reset_wheel_pose() -> void:
	for wheel: Node3D in wheels.get_children():
		wheel.basis = Basis.IDENTITY
		var tire: Node3D = wheel.get_child(0)
		tire.position = Vector3(0, _wheel_radius(wheel.position.z > 0.0) - position.y - wheel.position.y, 0)
	rear_angle = 0.0
	rear_axle_roll = 0.0


func _wheel_radius(rear: bool) -> float:
	if profile_index == STARTER:
		return STARTER_REAR_RADIUS if rear else STARTER_FRONT_RADIUS
	return REAR_WHEEL_RADIUS if rear else FRONT_WHEEL_RADIUS


func _physics_process(delta: float) -> void:
	drive_effort = 0.0
	if freeze:
		return
	rear_angle = move_toward(rear_angle, controls.steer * _steer_limit, delta * STEER_RATE)
	var braking := clampf(controls.brake_amount, 0.0, 1.0)
	var request: float = absf(controls.drive)
	var direction: float = signf(controls.drive)
	var forward_speed := absf(linear_velocity.dot(global_basis.z.normalized()))
	var crawl := 0.0
	if direction != 0.0 and braking == 0.0:
		var ground_speed := linear_velocity.slide(global_basis.y.normalized()).length()
		crawl = 1.0 - smoothstep(CRAWL_SPEED, NORMAL_DRIVE_SPEED, ground_speed)
	var lateral_damping := lerpf(LATERAL_DAMPING, CRAWL_LATERAL_DAMPING, crawl)
	# Recover speed lost to a tight turn once the wheels are rolling.
	var turn := absf(sin(rear_angle)) * crawl * smoothstep(0.05, 0.18, forward_speed)
	var profile := PROFILES[profile_index]
	var drive_damping := lerpf(profile.get("drive_damping", DRIVE_DAMPING), CRAWL_DRIVE_DAMPING, turn)
	# Give the first part of the slider more travel for lining up the forks.
	var pedal := lerpf(0.6 * request + 0.4 * request * request, request, smoothstep(0.15, 0.25, request))
	var three_wheel := profile_index == STARTER
	var speed_limit: float = profile.get("forward_speed", FORWARD_SPEED) if direction >= 0.0 \
		else profile.get("reverse_speed", REVERSE_SPEED)
	var target := pedal * speed_limit
	var drive_force: float = profile.get("drive_force", MAX_DRIVE_FORCE)
	var release_drag: float = profile.release_drag
	var release_force: float = profile.release_force
	var space := get_world_3d().direct_space_state
	var up := global_basis.y
	var axle_demand := 0.0 if three_wheel else _rear_axle_demand(space, up)
	rear_axle_roll = clampf(axle_demand, -REAR_AXLE_TRAVEL, REAR_AXLE_TRAVEL)
	var axle_roll := Basis(Vector3.BACK, rear_axle_roll)
	var axle_stop := smoothstep(REAR_AXLE_TRAVEL, REAR_AXLE_TRAVEL + REAR_AXLE_STOP_RANGE, absf(axle_demand))
	var total_support := 0.0
	var rear_support := 0.0
	var side_support := 0.0
	var left_support := 0.0
	var scrub := 0.0
	var steering_ratio := tan(rear_angle)
	for wheel: Node3D in wheels.get_children():
		if three_wheel and wheel == _rear_right:
			continue
		var is_rear := wheel.position.z > 0.0
		var radius := _wheel_radius(is_rear)
		var width := REAR_WHEEL_WIDTH if is_rear else FRONT_WHEEL_WIDTH
		if three_wheel:
			width = STARTER_REAR_WIDTH if is_rear else STARTER_FRONT_WIDTH
		# Both rear tires point around the same turn centre on the front axle.
		var steer_angle := atan2(steering_ratio,
			1.0 - wheel.position.x * steering_ratio / (2.0 * wheel.position.z)) if is_rear else 0.0
		var steer_basis := Basis(Vector3.UP, steer_angle)
		var origin := wheel.global_position
		if is_rear:
			var offset := Vector3.RIGHT * wheel.position.x
			origin += global_basis * (axle_roll * offset - offset)
			steer_basis = axle_roll * steer_basis
		wheel.basis = steer_basis
		var tire_mesh: Node3D = wheel.get_child(0)
		var hit := _ground_hit(space, origin, up, SUSPENSION_LENGTH)
		if hit.is_empty():
			tire_mesh.global_position = origin + up * (radius - SUSPENSION_LENGTH)
			continue
		var contact: Vector3 = hit.position
		var normal: Vector3 = hit.normal
		var distance := origin.distance_to(contact)
		var arm := contact - global_position
		var velocity := linear_velocity + angular_velocity.cross(arm - global_basis * center_of_mass)
		# The single rear steering assembly carries the rear load through one contact.
		var spring := 1.55 if three_wheel and is_rear else 1.0
		var support := clampf(((SUSPENSION_LENGTH - distance) * 80000.0 - velocity.dot(normal) * 5500.0)
			* spring, 0.0, 22000.0)
		var camber := clampf(absf(normal.dot(tire_mesh.global_basis.y)), 0.0, 1.0)
		# The tread edge meets the plane on slopes and when the axle rocks.
		var tread_height := radius * sqrt(1.0 - camber * camber) + width * 0.5 * camber
		var display_offset := minf(tread_height / up.dot(normal), radius + 0.065)
		tire_mesh.global_position = contact + up * display_offset
		var forward := (-wheel.global_basis.z).slide(normal).normalized()
		var sideways := forward.cross(normal)
		var speed := velocity.dot(forward)
		var lateral := -velocity.dot(sideways) * lateral_damping
		var grip := support * 0.95
		var traction := -speed * ROLLING_DAMPING
		if not is_rear:
			var speed_error := speed - direction * target
			if crawl > 0.0:
				# At a crawl, let the inner and outer drive tires roll at different speeds.
				var across := global_basis.x * arm.dot(global_basis.x)
				speed_error -= angular_velocity.cross(across).dot(forward) * crawl
			if speed_error * direction < 0.0:
				traction = clampf(-speed_error * drive_damping, -drive_force, drive_force)
				drive_effort += (1.0 - braking) * minf(absf(traction), grip) / (2.0 * drive_force)
			else:
				# Let a lower pedal target blend into the same drag used on release.
				traction = -speed_error * release_drag - clampf(speed_error / RELEASE_BLEND_SPEED, -1.0, 1.0) * release_force
		if braking > 0.0:
			traction = lerpf(traction, -speed * BRAKE_DAMPING, braking)
			# Brake grip resists the grade even as rolling speed approaches zero.
			if normal.y > 0.35:
				var grade_force := support / normal.y
				var brake_grip := grip * braking
				traction += clampf(grade_force * forward.y, -brake_grip, brake_grip)
				lateral += clampf(grade_force * sideways.y, -brake_grip, brake_grip)
		var tire := (forward * traction + sideways * lateral).limit_length(grip)
		var normal_arm := arm
		if is_rear:
			# A free axle sends vertical support through the centre pin.
			normal_arm -= global_basis.x * arm.dot(global_basis.x) * (1.0 - axle_stop)
		apply_force(normal * support, normal_arm)
		apply_force(tire, arm)
		total_support += support
		var roll_support := support
		if is_rear:
			rear_support += support
			roll_support *= axle_stop
		side_support += roll_support
		if wheel.position.x < 0:
			left_support += roll_support
		if support > 0.0:
			scrub = maxf(scrub, absf(velocity.dot(sideways)))

	grounded = total_support > 1.0
	tire_scrub = scrub
	if grounded:
		var fore_aft := minf(rear_support, total_support - rear_support)
		var side_to_side := minf(left_support, side_support - left_support)
		# A near-empty axle or side leaves little support against a tip.
		support_margin = 2.0 * minf(fore_aft / total_support, side_to_side / maxf(side_support, 1.0))
	else:
		support_margin = 0.0


func _rear_axle_demand(space: PhysicsDirectSpaceState3D, up: Vector3) -> float:
	var probe_lift := up * REAR_AXLE_PROBE_MARGIN
	var length := SUSPENSION_LENGTH + 2.0 * REAR_AXLE_PROBE_MARGIN
	var left := _ground_hit(space, _rear_left.global_position + probe_lift, up, length)
	var right := _ground_hit(space, _rear_right.global_position + probe_lift, up, length)
	if not left.is_empty() and not right.is_empty():
		var height_delta: Vector3 = right.position - left.position
		return atan2(height_delta.dot(up), _rear_right.position.x - _rear_left.position.x)
	return (float(not right.is_empty()) - float(not left.is_empty())) * (REAR_AXLE_TRAVEL + REAR_AXLE_STOP_RANGE)


func _ground_hit(space: PhysicsDirectSpaceState3D, origin: Vector3, up: Vector3, length: float) -> Dictionary:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin - up * length, 1))
	if not hit.is_empty() and up.dot(hit.normal) < 0.35:
		return {}
	return hit
