extends RigidBody3D

signal fork_struck(at: Vector3, strength: float)
## Severity is the contact impulse over HAZARD_STRIKE, 1.0 at the threshold.
signal hazard_struck(kind: String, severity: float)

const RackFrame := preload("res://scripts/rack_frame.gd")
const WetGround := preload("res://scripts/wet_ground.gd")
# One step's contact impulse per kg of truck that counts as a hard hit. Full drive against a wall is under 0.05.
const HAZARD_STRIKE := 0.30
const POST_NAMES: Array[String] = ["Guard", "Bollard", "Column", "Post"]
const CROSSING_LAYER := 8
const DRY_GRIP := 0.95
# Grip tires upgrade: wet_grip and loose_grip while fitted.
const GRIP_TIRES_WET := 1.15
const GRIP_TIRES_LOOSE := 1.1
const ReachArt := preload("res://art/kit/reach_truck.gd")

const COUNTERBALANCE := 0
const COMPACT := 1
const STARTER := 2
const REACH := 3
const PNEUMATIC := 4
const ROUGH_HEAVY := 5
const ROUGH_NIMBLE := 6
const STAND_UP := 7
const INDUSTRIAL := 8
const HANDLER := 9
const PNEUMATIC_FRONT_RADIUS := 0.37
const PNEUMATIC_REAR_RADIUS := 0.29
const PNEUMATIC_FRONT_WIDTH := 0.245
const PNEUMATIC_REAR_WIDTH := 0.205
const PNEUMATIC_RIDE_HEIGHT := 0.46
const PNEUMATIC_CAB_OFFSET := Vector3(0, 0.06, -0.06)
const STARTER_FRONT_RADIUS := 0.192
const STARTER_REAR_RADIUS := 0.143
const STARTER_FRONT_WIDTH := 0.137
const STARTER_REAR_WIDTH := 0.126
const FRONT_WHEEL_RADIUS := 0.28
const COMPACT_FRONT_RADIUS := 0.33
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
const OVERTURNED_UP := 0.45
const STRANDED_UP := 0.866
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
		"track": 0.53, "wheelbase": 0.61, "mast_z": -1.00, "size": Vector3(0.96, 0.49, 1.66),
		"release_drag": 1200.0, "release_force": 900.0,
	},
	{
		"name": "Mini Electric", "capacity": 600, "warehouse_load": 480.0, "lift": 1.68, "steer": 1.05,
		"mass": 1260.0, "centre": Vector3(0, 0.02, 0.02), "inertia": Vector3(290, 220, 245),
		"track": 0.379, "wheelbase": 0.49, "mast_z": -0.65, "size": Vector3(0.66, 0.34, 1.28),
		"release_drag": 1150.0, "release_force": 660.0, "forward_speed": 3.2, "reverse_speed": 2.3,
		"drive_force": 2750.0, "drive_damping": 4000.0, "guard_size": Vector3(0.804, 0.07, 0.90),
		"electric": true,
		"guard_centre": Vector3(0, 1.44, 0.15),
	},
	{
		"name": "Reach Truck", "capacity": 850, "warehouse_load": 700.0, "lift": ReachArt.LIFT,
		"steer": 0.97, "fork_shift": 0.16, "reach": ReachArt.REACH, "electric": true,
		"mass": 2500.0, "centre": Vector3(0, -0.09, 0.22), "inertia": Vector3(710, 790, 620),
		"size": Vector3(1.12, 0.73, 1.24), "chassis_centre": Vector3(0, -0.005, 0.42),
		"guard_size": Vector3(1.07, 0.07, 0.99), "guard_centre": Vector3(0, 1.72, 0.49),
		"release_drag": 1600.0, "release_force": 950.0, "forward_speed": 2.8, "reverse_speed": 2.4,
		"drive_force": 5150.0, "drive_damping": 4950.0,
	},
	{
		"name": "Pneumatic Diesel", "capacity": 1550, "warehouse_load": 1350.0, "lift": 2.35,
		"steer": 0.70, "track": 0.65, "wheelbase": 0.85, "mast_z": -1.22, "mast_y": -0.455,
		"mass": 2820.0, "centre": Vector3(0, -0.17, 0.20), "inertia": Vector3(990, 1080, 890),
		"size": Vector3(1.22, 0.55, 2.325), "chassis_centre": Vector3(0, 0.055, 0.061),
		"guard_size": GUARD_SIZE, "guard_centre": GUARD_CENTRE + Vector3.UP * PNEUMATIC_CAB_OFFSET.y,
		"release_drag": 1740.0, "release_force": 850.0, "forward_speed": 4.6, "reverse_speed": 2.85,
		"drive_force": 7900.0, "drive_damping": 3250.0, "diesel": true,
		"cab_offset": PNEUMATIC_CAB_OFFSET, "rolling_scale": 1.45,
		"front_tire": Vector2(PNEUMATIC_FRONT_RADIUS, PNEUMATIC_FRONT_WIDTH),
		"rear_tire": Vector2(PNEUMATIC_REAR_RADIUS, PNEUMATIC_REAR_WIDTH),
		"suspension_length": 0.702, "spring": 62000.0, "damper": 4800.0,
	},
	{
		"name": "Rough-terrain Heavy", "capacity": 2600, "warehouse_load": 2200.0, "lift": 2.35,
		"steer": 0.60, "track": 0.80, "rear_track": 0.77, "wheelbase": 1.08,
		"mast_z": -1.43, "mast_y": -0.574, "ride_height": 0.60, "cab_offset": Vector3(0, 0.16, -0.06),
		"mass": 4580.0, "centre": Vector3(0, -0.31, 0.20), "inertia": Vector3(2380, 2860, 1570),
		"size": Vector3(1.49, 0.65, 2.73), "chassis_centre": Vector3(0, 0.02, 0.16),
		"guard_size": Vector3(1.40, 0.09, 1.52), "guard_centre": Vector3(0, 1.62, -0.05),
		"front_tire": Vector2(0.49, 0.31), "rear_tire": Vector2(0.39, 0.265),
		"release_drag": 2450.0, "release_force": 1150.0, "forward_speed": 3.6, "reverse_speed": 2.4,
		"drive_force": 11300.0, "drive_damping": 5800.0,
		"suspension_length": 0.852, "spring": 105000.0, "damper": 7400.0, "support_limit": 36000.0,
		"gravel_grip": 0.78, "mud_grip": 0.49, "rolling_scale": 1.8, "diesel": true,
	},
	{
		"name": "Rough-terrain Nimble", "capacity": 1650, "warehouse_load": 1150.0, "lift": 2.35,
		"steer": 0.615, "track": 0.67, "rear_track": 0.64, "wheelbase": 0.81,
		"mast_z": -1.13, "mast_y": -0.496, "ride_height": 0.50, "cab_offset": Vector3(0, 0.07, -0.04),
		"mass": 2950.0, "centre": Vector3(0, -0.19, 0.13), "inertia": Vector3(1090, 1170, 950),
		"size": Vector3(1.19, 0.53, 2.20), "chassis_centre": Vector3(0, 0.02, 0.12),
		"guard_size": Vector3(1.14, 0.08, 1.13), "guard_centre": Vector3(0, 1.53, 0.005),
		"front_tire": Vector2(0.40, 0.25), "rear_tire": Vector2(0.33, 0.22),
		"release_drag": 1580.0, "release_force": 820.0, "forward_speed": 4.6, "reverse_speed": 3.15,
		"drive_force": 5200.0, "drive_damping": 3800.0, "all_wheel_drive": true,
		"suspension_length": 0.730, "spring": 74000.0, "damper": 4800.0, "support_limit": 28000.0,
		"gravel_grip": 0.75, "mud_grip": 0.63, "rolling_scale": 1.55, "diesel": true,
	},
	{
		"name": "Stand-up Electric", "capacity": 800, "warehouse_load": 650.0, "lift": 1.57,
		"steer": 0.66, "track": 0.45, "rear_track": 0.34, "wheelbase": 0.64,
		"mast_z": -0.91, "mast_y": -0.376, "ride_height": 0.38,
		"mass": 1720.0, "centre": Vector3(0, -0.18, 0.19), "inertia": Vector3(500, 520, 405),
		"size": Vector3(0.94, 0.52, 1.67), "chassis_centre": Vector3.ZERO,
		"guard_size": Vector3(0.94, 0.08, 1.02), "guard_centre": Vector3(0, 1.63, 0.25),
		"front_tire": Vector2(0.25, 0.18), "rear_tire": Vector2(0.18, 0.14), "tread_inset": 0.009,
		"release_drag": 1650.0, "release_force": 1000.0, "forward_speed": 3.25, "reverse_speed": 2.8,
		"drive_force": 3950.0, "drive_damping": 5300.0, "electric": true,
		"suspension_length": 0.565, "spring": 78000.0, "damper": 4800.0,
	},
	{
		"name": "Heavy Diesel", "capacity": 7500, "warehouse_load": 5100.0, "lift": 3.80,
		"load_centre": 0.60, "load_ratings": {0.60: 7500, 0.90: 5800, 1.20: 4700},
		"steer": 0.77, "track": 0.94, "rear_track": 0.89, "wheelbase": 1.32,
		"mast_z": -1.78, "mast_y": -0.645, "ride_height": 0.65, "cab_offset": Vector3(0, 0.42, 0.30),
		"mass": 11500.0, "centre": Vector3(0, -0.15, 0.40), "inertia": Vector3(13100, 15400, 8000),
		"size": Vector3(1.98, 0.80, 3.62), "chassis_centre": Vector3(0, 0.10, 0.16),
		"guard_size": Vector3(1.68, 0.10, 1.48), "guard_centre": Vector3(0, 1.99, 0.25),
		"front_tire": Vector2(0.50, 0.32), "rear_tire": Vector2(0.40, 0.28), "front_tread_inset": 0.030,
		"release_drag": 6800.0, "release_force": 3300.0, "forward_speed": 3.8, "reverse_speed": 2.6,
		"drive_force": 22600.0, "drive_damping": 15000.0, "side_damping": 4.4, "diesel": true,
		"suspension_length": 0.855, "spring": 375000.0, "damper": 23800.0, "support_limit": 105000.0,
		"gravel_grip": 0.66, "mud_grip": 0.25, "rolling_scale": 3.6,
	},
	{
		"name": "Empty Container Handler", "capacity": 4500, "warehouse_load": 2250.0, "lift": 6.05,
		"steer": 0.73, "track": 1.32, "rear_track": 1.19, "wheelbase": 1.78,
		"mast_z": -2.34, "mast_y": -0.795, "ride_height": 0.80, "cab_offset": Vector3(0.47, 0.81, 0.49),
		"mass": 17600.0, "centre": Vector3(0, -0.13, 0.42), "inertia": Vector3(29000, 34500, 16500),
		"size": Vector3(2.80, 1.05, 4.56), "chassis_centre": Vector3(0, 0.17, 0.19),
		"guard_size": Vector3(1.43, 0.12, 1.69), "guard_centre": Vector3(0.47, 2.54, 0.45),
		"front_tire": Vector2(0.64, 0.40), "rear_tire": Vector2(0.49, 0.34),
		"release_drag": 9000.0, "release_force": 4400.0, "forward_speed": 3.25, "reverse_speed": 2.45,
		"drive_force": 26500.0, "drive_damping": 18000.0, "side_damping": 6.3, "diesel": true,
		"suspension_length": 1.06, "spring": 330000.0, "damper": 24000.0, "support_limit": 130000.0,
		"rolling_scale": 4.0,
	},
]

@export var controls_path := NodePath("../DriveInput")

@onready var controls = get_node(controls_path)
@onready var wheels: Node3D = $Wheels
@onready var _rear_left: Node3D = $Wheels/RearLeft
@onready var _rear_right: Node3D = $Wheels/RearRight
@onready var mast = $MastMount
@onready var _chassis_collision: CollisionShape3D = $ChassisCollision
@onready var _guard_collision: CollisionShape3D = $OverheadGuard

var profile_index := 0
var rear_angle := 0.0
var rear_axle_roll := 0.0
var support_margin := 1.0
var tire_scrub := 0.0
var drive_effort := 0.0
var grounded := false
# Tire grip on wet ground: rain's grip multiplier is scaled by this and capped at dry grip.
# 1.0 is a standard tire; Grip tires raise it.
var wet_grip := 1.0
# Grip on gravel and mud is scaled by this and capped at dry concrete grip.
var loose_grip := 1.0
# Blue spot upgrade: workers and the inspector give way sooner.
var blue_spot := false
var _steer_limit := REAR_STEER
var _body_contact := false
var _reach_legs: Array[CollisionShape3D] = []


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	_body_contact = false
	var strength := 0.0
	var at := Vector3.ZERO
	var hazard := ""
	var severity := 0.0
	for index: int in state.get_contact_count():
		var shape := state.get_contact_local_shape(index)
		var owner := shape_owner_get_owner(shape_find_owner(shape))
		if owner == _chassis_collision or owner == _guard_collision:
			_body_contact = true
		var impulse := state.get_contact_impulse(index).length()
		if impulse > mass * HAZARD_STRIKE:
			var kind := _hazard_kind(state.get_contact_collider_object(index))
			if not kind.is_empty() and (hazard.is_empty() or kind == hazard):
				hazard = kind
				severity = maxf(severity, impulse / (mass * HAZARD_STRIKE))
		if owner == null or not owner.has_meta("fork_tine"):
			continue
		var body := state.get_contact_collider_object(index) as PhysicsBody3D
		if body == null or (not body is RackFrame and not body.has_meta("steel_contact")):
			continue
		var hit := state.get_contact_impulse(index).length()
		if hit > strength:
			strength = hit
			at = state.get_contact_local_position(index)
	if strength > 15.0:
		fork_struck.emit.call_deferred(at, clampf(strength / 180.0, 0.15, 1.0))
	if not hazard.is_empty():
		hazard_struck.emit.call_deferred(hazard, severity)


static func _hazard_kind(body: Object) -> String:
	if body is RackFrame:
		return "rack"
	if body is AnimatableBody3D and (body.collision_layer & CROSSING_LAYER) != 0:
		return "traffic"
	if body is StaticBody3D:
		for word: String in POST_NAMES:
			if word in str(body.name):
				return "post"
	return ""


func is_tipped() -> bool:
	var up := global_basis.y.y
	# A rollover can stop on the chassis or guard before the truck lies flat.
	return up < OVERTURNED_UP or (up < STRANDED_UP and _body_contact and support_margin < 0.08
		and linear_velocity.length() < 0.25 and angular_velocity.length() < 0.25)


static func rated_capacity(profile: int, load_centre: float) -> int:
	var spec := PROFILES[profile]
	var ratings: Dictionary = spec.get("load_ratings", {})
	if ratings.is_empty():
		return spec.capacity
	for centre: float in ratings:
		if load_centre <= centre + 0.001:
			return ratings[centre]
	return 0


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
	if index == REACH:
		$Wheels/FrontLeft.position = _probe_anchor(ReachArt.LOAD_HUB)
		$Wheels/FrontRight.position = _probe_anchor(ReachArt.LOAD_HUB * Vector3(-1, 1, 1))
		_rear_left.position = _probe_anchor(ReachArt.CASTER_HUB)
		_rear_right.position = _probe_anchor(ReachArt.DRIVE_HUB)
	else:
		$Wheels/FrontLeft.position = Vector3(-spec.track, 0.13, -spec.wheelbase)
		$Wheels/FrontRight.position = Vector3(spec.track, 0.13, -spec.wheelbase)
		var rear_track: float = spec.get("rear_track", spec.track)
		_rear_left.position = Vector3(0.0 if three_wheel else -rear_track, 0.13, spec.wheelbase)
		_rear_right.position = Vector3(rear_track, 0.13, spec.wheelbase)
	_configure_reach_legs(index == REACH)
	_rear_right.visible = not three_wheel
	rear_axle_roll = 0.0
	var collision: CollisionShape3D = $ChassisCollision
	var shape := BoxShape3D.new()
	shape.size = spec.size
	collision.shape = shape
	collision.position = spec.get("chassis_centre", Vector3(0, 0.04, 0.02))
	var art_scale: Vector3 = spec.size / (PROFILES[0].size as Vector3)
	$TruckArt.configure_profile(index, art_scale)
	var guard := BoxShape3D.new()
	guard.size = spec.get("guard_size", GUARD_SIZE * art_scale)
	$OverheadGuard.shape = guard
	$OverheadGuard.position = spec.get("guard_centre", GUARD_CENTRE * art_scale)
	mast.position = ReachArt.MAST if index == REACH else Vector3(0, spec.get("mast_y", -0.4), spec.mast_z)
	mast.rotation.x = 0.0 if index in [REACH, HANDLER] else -0.0233
	mast.configure_reach(spec.get("reach", 0.0))
	mast.configure_heavy(index >= INDUSTRIAL, index == HANDLER)
	mast.max_height = spec.lift
	mast.tilt_back_limit = deg_to_rad(5.0) if index == STAND_UP else mast.TILT_BACK
	mast.set_compact_art(index == COMPACT)
	mast.set_mini_art(index == STARTER)
	mast.set_stand_up_art(index == STAND_UP)
	mast.configure_attachment(spec.get("fork_shift", 0.0),
		spec.get("fork_spacing", mast.HEAVY_SPACING if index == INDUSTRIAL else mast.FIXED_SPACING))


func _probe_anchor(hub: Vector3) -> Vector3:
	# The rear drive compartment carries more empty weight than the load wheels.
	return Vector3(hub.x, 0.121 if hub.z < 0.0 else 0.062, hub.z)


func _configure_reach_legs(active: bool) -> void:
	if active and _reach_legs.is_empty():
		for side: float in [-1.0, 1.0]:
			var leg := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(0.13, 0.14, 1.08)
			leg.shape = shape
			leg.position = Vector3(side * 0.495, -0.27, -0.70)
			add_child(leg)
			_reach_legs.append(leg)
	for leg: CollisionShape3D in _reach_legs:
		leg.disabled = not active


func reset_wheel_pose() -> void:
	_body_contact = false
	for wheel: Node3D in wheels.get_children():
		wheel.basis = Basis.IDENTITY
		var tire: Node3D = wheel.get_child(0)
		tire.position = Vector3(0, _wheel_radius(wheel.position.z > 0.0, wheel) - position.y - wheel.position.y, 0)
	rear_angle = 0.0
	rear_axle_roll = 0.0


func _wheel_radius(rear: bool, wheel: Node3D = null) -> float:
	if profile_index == REACH:
		return (ReachArt.CASTER_TIRE.x if wheel == _rear_left else ReachArt.DRIVE_TIRE.x) if rear else ReachArt.LOAD_TIRE.x
	if profile_index == STARTER:
		return STARTER_REAR_RADIUS if rear else STARTER_FRONT_RADIUS
	var size: Vector2 = PROFILES[profile_index].get("rear_tire" if rear else "front_tire", Vector2.ZERO)
	if size != Vector2.ZERO:
		return size.x
	if rear:
		return REAR_WHEEL_RADIUS
	return COMPACT_FRONT_RADIUS if profile_index == COMPACT else FRONT_WHEEL_RADIUS


func wheel_width(rear: bool, wheel: Node3D) -> float:
	if profile_index == REACH:
		return (ReachArt.CASTER_TIRE.y if wheel == _rear_left else ReachArt.DRIVE_TIRE.y) if rear else ReachArt.LOAD_TIRE.y
	if profile_index == STARTER:
		return STARTER_REAR_WIDTH if rear else STARTER_FRONT_WIDTH
	var spec := PROFILES[profile_index]
	var default := Vector2(0, REAR_WHEEL_WIDTH if rear else FRONT_WHEEL_WIDTH)
	var size: Vector2 = spec.get("rear_tire" if rear else "front_tire", default)
	return size.y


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
	var reach_truck := profile_index == REACH
	var turn := absf(sin(rear_angle)) * crawl * smoothstep(0.05, 0.18, forward_speed)
	var profile := PROFILES[profile_index]
	var all_wheel_drive: bool = profile.get("all_wheel_drive", false)
	var driven_wheels := 4.0 if all_wheel_drive else (1.0 if reach_truck else 2.0)
	var support_limit: float = profile.get("support_limit", 22000.0)
	var travel: float = profile.get("suspension_length", SUSPENSION_LENGTH)
	var stiffness: float = profile.get("spring", 80000.0)
	var damping: float = profile.get("damper", 5500.0)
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
	var axle_demand := 0.0 if three_wheel or reach_truck else _rear_axle_demand(space, up, travel)
	rear_axle_roll = clampf(axle_demand, -REAR_AXLE_TRAVEL, REAR_AXLE_TRAVEL)
	var axle_roll := Basis(Vector3.BACK, rear_axle_roll)
	var axle_stop := 1.0 if reach_truck else smoothstep(
		REAR_AXLE_TRAVEL, REAR_AXLE_TRAVEL + REAR_AXLE_STOP_RANGE, absf(axle_demand))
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
		var radius := _wheel_radius(is_rear, wheel)
		var width := wheel_width(is_rear, wheel)
		# Both rear tires point around the same turn centre on the front axle.
		var wheelbase: float = 2.0 * wheel.position.z
		var steer_offset := wheel.position.x
		if reach_truck:
			wheelbase = ReachArt.DRIVE_HUB.z - ReachArt.LOAD_HUB.z
			steer_offset -= ReachArt.DRIVE_HUB.x
		var steer_angle := atan2(steering_ratio,
			1.0 - steer_offset * steering_ratio / maxf(wheelbase, 0.1)) if is_rear else 0.0
		var steer_basis := Basis(Vector3.UP, steer_angle)
		var origin := wheel.global_position
		if is_rear:
			var offset := Vector3.RIGHT * wheel.position.x
			origin += global_basis * (axle_roll * offset - offset)
			steer_basis = axle_roll * steer_basis
		wheel.basis = steer_basis
		var tire_mesh: Node3D = wheel.get_child(0)
		var hit := _ground_hit(space, origin, up, travel)
		if hit.is_empty():
			tire_mesh.global_position = origin + up * (radius - travel)
			continue
		var contact: Vector3 = hit.position
		var normal: Vector3 = hit.normal
		var distance := origin.distance_to(contact)
		var arm := contact - global_position
		var velocity := linear_velocity + angular_velocity.cross(arm - global_basis * center_of_mass)
		# The single rear steering assembly carries the rear load through one contact.
		var spring := 1.55 if three_wheel and is_rear else 1.0
		var support := clampf(((travel - distance) * stiffness - velocity.dot(normal) * damping)
			* spring, 0.0, support_limit)
		var camber := clampf(absf(normal.dot(tire_mesh.global_basis.y)), 0.0, 1.0)
		# The tread edge meets the plane on slopes and when the axle rocks.
		var shoulder_inset: float = profile.get("tread_inset", width * 0.20 if profile.has("front_tire") else 0.0)
		if not is_rear:
			shoulder_inset = profile.get("front_tread_inset", shoulder_inset)
		var tread_half := width * 0.5 - shoulder_inset
		var tread_height := radius * sqrt(1.0 - camber * camber) + tread_half * camber
		var display_offset := minf(tread_height / up.dot(normal), radius + 0.065)
		tire_mesh.global_position = contact + up * display_offset
		var forward := (-wheel.global_basis.z).slide(normal).normalized()
		var sideways := forward.cross(normal)
		var speed := velocity.dot(forward)
		var lateral: float = -velocity.dot(sideways) * lateral_damping * profile.get("side_damping", 1.0)
		var surface: Object = hit.collider
		var grip := support * _ground_grip(surface, profile) * _rain_grip(surface, contact)
		var rolling_drag: float = ROLLING_DAMPING * profile.get("rolling_scale", 1.0)
		var driven := wheel == _rear_right if reach_truck else (all_wheel_drive or not is_rear)
		var traction := -speed * rolling_drag
		if driven:
			var speed_error := speed - direction * target
			if crawl > 0.0 and not reach_truck:
				# At a crawl, let the inner and outer drive tires roll at different speeds.
				var across := global_basis.x * arm.dot(global_basis.x)
				speed_error -= angular_velocity.cross(across).dot(forward) * crawl
			if speed_error * direction < 0.0:
				traction = clampf(-speed_error * drive_damping, -drive_force, drive_force)
				drive_effort += (1.0 - braking) * minf(absf(traction), grip) / (driven_wheels * drive_force)
			else:
				# Let a lower pedal target blend into the same drag used on release.
				traction = -speed_error * release_drag - clampf(speed_error / RELEASE_BLEND_SPEED, -1.0, 1.0) * release_force
		if braking > 0.0:
			traction = lerpf(traction, -speed * BRAKE_DAMPING * profile.get("side_damping", 1.0), braking)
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


func _ground_grip(surface: Object, profile: Dictionary) -> float:
	match surface.get_meta("ground", &""):
		&"gravel":
			return minf(DRY_GRIP, profile.get("gravel_grip", 0.52 if profile_index == PNEUMATIC else 0.42) * loose_grip)
		&"mud":
			return minf(DRY_GRIP, profile.get("mud_grip", 0.35 if profile_index == PNEUMATIC else 0.23) * loose_grip)
	if surface.get_meta("wet_paving", false):
		return 0.64 if profile_index == PNEUMATIC or profile.has("mud_grip") else 0.29
	return DRY_GRIP


## Grip left in rain at a tire contact: 1.0 on dry ground.
func _rain_grip(surface: Object, at: Vector3) -> float:
	if not surface.has_meta(WetGround.RAIN):
		return 1.0
	return minf(1.0, (surface.get_meta(WetGround.RAIN) as WetGround).grip_at(at, surface) * wet_grip)


func _rear_axle_demand(space: PhysicsDirectSpaceState3D, up: Vector3, travel: float) -> float:
	var probe_lift := up * REAR_AXLE_PROBE_MARGIN
	var length := travel + 2.0 * REAR_AXLE_PROBE_MARGIN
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
