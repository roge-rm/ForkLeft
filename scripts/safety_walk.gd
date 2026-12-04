extends Node3D
## Safety walk: an inspector walks the event's loop of lanes for part of the shift. Driving over
## SPEED_LIMIT within NEAR of them, or touching them with the truck, is an incident: a fine and a
## radio call, then COOLDOWN before the next one counts. A walk with no incidents earns CREDIT.
## The inspector stops for a truck that comes close and steps off the lane line away from it,
## sooner for a truck with the Blue spot upgrade.

const Inspector := preload("res://art/kit/inspector_art.gd")
const Economy := preload("res://scripts/career_economy.gd")
# Metres per second and metres, truck centre to inspector.
const SPEED_LIMIT := 1.5
const NEAR := 4.0
# Gap between the truck's bodies and the inspector that counts as contact, in metres.
const CONTACT := 0.15
const COOLDOWN := 6.0
const FINE := 30
const MAX_FINES := 3
const CREDIT := 20
const WALK_SPEED := 1.1
# The inspector stops with a truck this close and steps up to ASIDE off the lane line,
# which stays clear of racks and pallets on Cedar's lanes.
const STOP_RANGE := 3.2
# With the Blue spot upgrade the inspector stops this far out instead.
const BLUE_SPOT_RANGE := 5.0
const ASIDE := 0.45
const ASIDE_SPEED := 1.4

var route: Array = []
var start := 0.0
var length := 0.0
var incidents := 0
## "" before the walk, "walking", then "done".
var state := ""
var inspector: Inspector
var _next := 1
var _line := Vector3.ZERO
var _aside := 0.0
var _last_incident := -INF
var _probe: PhysicsShapeQueryParameters3D


func _init(event: Dictionary) -> void:
	name = "SafetyWalk"
	route = event.route
	start = event.start
	length = event.length


func _ready() -> void:
	inspector = Inspector.new()
	inspector.name = "Inspector"
	add_child(inspector)
	inspector.visible = false
	_line = route[0]
	inspector.position = _line
	_face(route[1] - route[0], 1.0)
	var body := CapsuleShape3D.new()
	body.radius = 0.25 + CONTACT
	body.height = 1.75
	_probe = PhysicsShapeQueryParameters3D.new()
	_probe.shape = body
	_probe.collision_mask = 0xFFFFFFFF


func fines() -> int:
	return mini(incidents, MAX_FINES) * FINE


## Moves the walk on by `delta` at shift time `clock`. Returns a radio message to post, or "".
func tick(delta: float, clock: float, truck: RigidBody3D) -> String:
	if state == "" and clock >= start:
		state = "walking"
		inspector.visible = true
		return "Safety walk on the floor. Keep it slow near the inspector."
	if state != "walking":
		return ""
	if clock >= start + length:
		state = "done"
		inspector.visible = false
		return "Safety walk's done. No write-ups, there's a credit on your invoice." if incidents == 0 \
			else "Safety walk's done."
	var gap := _flat(truck.global_position - inspector.global_position)
	var message := ""
	var touching := _touching(truck)
	var speeding := gap.length() < NEAR and _flat(truck.linear_velocity).length() > SPEED_LIMIT
	if (touching or speeding) and clock - _last_incident >= COOLDOWN:
		_last_incident = clock
		incidents += 1
		var fine := FINE if incidents <= MAX_FINES else 0
		message = "Contact with the inspector." if touching else "Inspector caught you speeding."
		if fine > 0:
			message += " %s fine." % Economy.money(fine)
	_move(delta, gap, stop_range(truck))
	return message


## How close a truck gets before the inspector stops and steps aside.
static func stop_range(truck: Node) -> float:
	return BLUE_SPOT_RANGE if truck.get(&"blue_spot") == true else STOP_RANGE


func _move(delta: float, gap: Vector3, stop_at: float) -> void:
	var lane: Vector3 = route[_next] - _line
	var side := Vector3(-lane.z, 0, lane.x).normalized()
	var before := inspector.position
	if gap.length() < stop_at:
		# Stand still and step off the line, away from the truck.
		var away := -signf(gap.dot(side)) if absf(gap.dot(side)) > 0.05 else 1.0
		_aside = move_toward(_aside, away * ASIDE, ASIDE_SPEED * delta)
		_face(gap, delta * 6.0)
	elif absf(_aside) > 0.01:
		# Back onto the line before walking on, so corners never cut through a rack.
		_aside = move_toward(_aside, 0.0, ASIDE_SPEED * delta)
		_face(-side * signf(_aside), delta * 6.0)
	else:
		_aside = 0.0
		var step := minf(WALK_SPEED * delta, lane.length())
		_line += lane.normalized() * step if lane.length() > 0.0 else Vector3.ZERO
		if _line.distance_to(route[_next]) < 0.01:
			_line = route[_next]
			_next = (_next + 1) % route.size()
		_face(lane, delta * 8.0)
	inspector.position = _line + side * _aside
	inspector.walk(inspector.basis.inverse() * (inspector.position - before), delta)


func _face(direction: Vector3, weight: float) -> void:
	if _flat(direction).length() < 0.01:
		return
	var heading := atan2(-direction.x, -direction.z)
	inspector.rotation.y = lerp_angle(inspector.rotation.y, heading, clampf(weight, 0.0, 1.0))


## True when any of the truck's collision shapes, forks included, is within CONTACT of the inspector.
func _touching(truck: RigidBody3D) -> bool:
	if not is_inside_tree():
		return false
	_probe.transform = Transform3D(Basis.IDENTITY, inspector.global_position + Vector3.UP * 0.9)
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(_probe, 16):
		var collider: Object = hit.get("collider")
		if collider == truck:
			return true
	return false


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)
