extends RefCounted

## Orientation steps for a new career. Each one waits for the player's own input or the truck's state.

const Mast := preload("res://scripts/mast.gd")
const Delivery := preload("res://scripts/delivery.gd")

const STEPS: Array[Dictionary] = [
	{"text": "Steer left and right", "control": "steer"},
	{"text": "Drive forward", "control": "drive"},
	{"text": "Drive back", "control": "drive"},
	{"text": "Hold Brake to stop", "control": "brake"},
	{"text": "Slide from Brake to the right to park, then tap Parked to release", "control": "brake"},
	{"text": "Lower the forks to the floor", "control": "lift"},
	{"text": "Tilt back a little", "control": "tilt"},
	{"text": "Drive into the pallet", "control": "drive"},
	{"text": "Lift it off the floor", "control": "lift"},
	{"text": "Take it to the bay", "control": "drive"},
	{"text": "Lower it and back away", "control": "lift"},
]
const STEER := 0
const PARK := 4
const TILT := 6
const ENTER := 7
const CARRY := 9
const SET_DOWN := 10
## Metres to travel for the drive steps.
const TRAVEL := 0.8
## Back tilt range in radians that still lets the forks into a floor pallet.
const TILT_RANGE := Vector2(0.025, 0.09)
## Forks raised to this height at the start, so lowering them is a real step.
const START_HEIGHT := 0.35
const PAY: int = 150

var step := 0
var _origin := Vector3.ZERO
var _left := false
var _right := false
var _parked := false
var _held := 0.0


func begin(truck: RigidBody3D) -> void:
	step = 0
	_next_step(truck)


func done() -> bool:
	return step >= STEPS.size()


func prompt(mast: Node3D) -> String:
	if done():
		return "Orientation complete"
	if step == TILT and mast.tilt > TILT_RANGE.y:
		return "Too far. Tilt forward a touch"
	return STEPS[step].text


func control() -> String:
	return "" if done() else STEPS[step].control


## Checks the current step and moves on when it is done. Returns true on a change of step.
func advance(delta: float, controls: Control, truck: RigidBody3D, mast: Node3D, load: RigidBody3D,
		bay: Vector3, delivered: int) -> bool:
	if done():
		return false
	var heading := -truck.global_basis.z
	heading = Vector3(heading.x, 0.0, heading.z).normalized()
	var travelled := (truck.global_position - _origin).dot(heading)
	var carried: bool = load.tine_truck == truck and load.position.y > bay.y + 0.06
	var offset := load.global_position - bay
	var half := Delivery.BAY_HALF - Vector2(0.55, 0.45)
	var in_bay := absf(offset.x) <= half.x and absf(offset.z) <= half.y
	var complete := false
	match step:
		STEER:
			_left = _left or controls.steer < -0.3
			_right = _right or controls.steer > 0.3
			complete = _left and _right
		1:
			complete = controls.drive > 0.0 and travelled > TRAVEL
		2:
			complete = controls.drive < 0.0 and travelled < -TRAVEL
		3:
			var stopped := truck.linear_velocity.length() < 0.05
			_held = _held + delta if controls.service_braking() and stopped else 0.0
			complete = _held >= 0.3
		PARK:
			_parked = _parked or controls.parking_brake
			complete = _parked and not controls.parking_brake
		5:
			complete = mast.height <= Mast.MIN_HEIGHT + 0.02
		TILT:
			complete = mast.tilt >= TILT_RANGE.x and mast.tilt <= TILT_RANGE.y
		ENTER:
			complete = _forks_in(truck, mast, load, heading)
		8:
			complete = carried
		CARRY:
			complete = delivered > 0 or (carried and in_bay)
			if not complete and load.tine_truck != truck and not in_bay:
				step = ENTER
				_next_step(truck)
				return true
		SET_DOWN:
			complete = delivered > 0
			if not complete and load.tine_truck != truck and not in_bay:
				step = ENTER
				_next_step(truck)
				return true
	if complete:
		step += 1
		_next_step(truck)
	return complete


## Fork tips in the pallet's slots and past its middle.
func _forks_in(truck: RigidBody3D, mast: Node3D, load: RigidBody3D, heading: Vector3) -> bool:
	if mast.pallet_is_clear(load):
		return false
	var tips: PackedVector3Array = mast.tine_tips()
	if tips.is_empty():
		return false
	for tip: Vector3 in tips:
		if (tip - load.global_position).dot(heading) < 0.0:
			return false
	return truck.linear_velocity.length() < 1.5


func _next_step(truck: RigidBody3D) -> void:
	_origin = truck.global_position
	_left = false
	_right = false
	_parked = false
	_held = 0.0
