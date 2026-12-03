extends Node3D
## A driver from another firm. It drives up and down its lanes along Z, lifts its own loads and
## sets them down in its own bays. Time trials give it one load in the workyard. Two-crew shifts
## give it a plan of several loads, lane steering and the player's truck to give way to.

const Delivery := preload("res://scripts/delivery.gd")
const TruckScene := preload("res://scenes/truck.tscn")
const PalletScene := preload("res://scenes/pallet.tscn")
const Yard := preload("res://scripts/workyard.gd")
const Kit := preload("res://art/kit/service_kit.gd")
const Operator := preload("res://art/kit/operator_art.gd")

enum Stage { IDLE, APPROACH, LIFT, CARRY, SET_DOWN, WITHDRAW, REPOSITION, DONE, FAILED }

const HOLT_GREEN := Color("2F5A3C")
const HOLT_DEEP := Color("1E3528")
const HOLT_WORKWEAR := Color("3F6B4A")
# Truck centre to pallet centre when the forks are fully in.
const FORK_REACH := 1.67
# Truck centre to fork tips plus half a pallet, so a lane change clears the next load.
const LANE_CLEAR := 3.2
# Straight run before the forks meet the next load.
const RUN_IN := 3.4
# Lane steering, in metres and radians. The front axle is fixed and the rear wheels steer.
const FRONT_AXLE := 0.74
const LOOK_AHEAD := 2.6
const LOOK_BEHIND := 1.6
const MAX_LANE_ANGLE := 0.6
const FORWARD_GAIN := 1.4
const REVERSE_GAIN := 2.6

var stage := Stage.IDLE
var drive := 0.0
var steer := 0.0
var brake := true
var brake_amount: float:
	get:
		return float(brake)
var lift := 0.0
var tilt := 0.0
var truck: RigidBody3D
var pallet: RigidBody3D
var mast: Node3D
var crossing: AnimatableBody3D
var elapsed := 0.0
var finish_time := 0.0
var collected := false
## Loads in order, each {"pickup": Vector3, "bay": Vector3}. A bay north of its pickup is
## carried forward, a bay south of it in reverse. Each next pickup must lie north of where
## the truck ends the load before. Set before the node enters the tree.
var plan: Array = []
var start := Yard.RIVAL_START
var crew := false
## The player's truck, which a crew rival waits for.
var blocker: Node3D
var pallets: Array[RigidBody3D] = []
var current := 0
## Loads set down in their bays without damage.
var delivered := 0
var time_limit := 90.0
## Seconds a crew rival waits before driving to each load.
var pause := 0.0
var _stage_time := 0.0
var _settled := 0.0
var _lane_x := 0.0


func _ready() -> void:
	if plan.is_empty():
		plan = [{"pickup": Yard.RIVAL_PICKUP, "bay": Yard.RIVAL_BAY}]
	truck = TruckScene.instantiate()
	truck.controls_path = NodePath("..")
	truck.position = start
	var art := truck.get_node("TruckArt")
	if crew:
		art.enamel = HOLT_GREEN
		art.cap = HOLT_DEEP
	else:
		# Cream enamel with an ink cap so the rival reads apart from the player's yellow truck.
		art.enamel = Kit.ENAMEL_CREAM
		art.cap = Kit.INK
	add_child(truck)
	mast = truck.get_node("MastMount")
	var badge := Kit.label("HOLT LIFTING" if crew else "RIVAL", 0.23, Kit.IVORY if crew else Kit.INK, false, false, false)
	badge.outline_size = 10
	badge.outline_modulate = HOLT_DEEP if crew else Kit.IVORY
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.position = Vector3(0, 1.82, 0)
	truck.add_child(badge)
	if crew:
		_dress_holt(art)
	for index: int in plan.size():
		var load := PalletScene.instantiate()
		load.mass = Yard.LOAD_MASS
		load.position = plan[index].pickup + Vector3.UP * 0.002
		if crew:
			load.name = "HoltLoad%d" % (index + 1)
			load.contract_stock = true
			for side: float in [-1.0, 1.0]:
				var tag := Kit.label("H%d" % (index + 1), 0.22, Kit.IVORY, false, true, false)
				tag.outline_modulate = HOLT_DEEP
				tag.position = Vector3(0.21, 0.49, side * 0.41)
				tag.rotation.y = 0.0 if side > 0.0 else PI
				load.add_child(tag)
		add_child(load)
		pallets.append(load)
	pallet = pallets[0]
	reset(false)


## White lettering block on the counterweight and an operator in Holt green.
func _dress_holt(art: Node3D) -> void:
	var block := Kit.Builder.new()
	block.box(Vector3(0, 0.80, 1.005), Vector3(0.62, 0.20, 0.02), Kit.IVORY, 0.01)
	block.build(art, "HoltBlock", false)
	var name_plate := Kit.label("HOLT", 0.15, HOLT_DEEP, false, true, false)
	name_plate.position = Vector3(0, 0.80, 1.02)
	art.add_child(name_plate)
	var driver := Operator.new()
	driver.name = "HoltOperator"
	art.add_child(driver)
	driver.dress(Operator.normalise_profile({"body": 0, "skin": 2, "hair": 3, "headwear": 0, "vest": 0}))
	driver.recolour(HOLT_WORKWEAR)
	driver.seat(truck.profile_index)


func reset(active: bool) -> void:
	_hold()
	steer = 0.0
	tilt = 0.0
	mast.reset()
	Delivery.reset_body(truck, start, not active)
	truck.rear_angle = 0.0
	for index: int in pallets.size():
		var load := pallets[index]
		Delivery.reset_body(load, plan[index].pickup + Vector3.UP * 0.002, not active)
		load.tine_contact = false
		load.tine_truck = null
		if crew:
			load.cargo_damaged = false
	current = 0
	delivered = 0
	pallet = pallets[0]
	_lane_x = start.x
	elapsed = 0.0
	finish_time = 0.0
	collected = false
	_settled = 0.0
	_enter(Stage.APPROACH if active else Stage.IDLE)
	set_physics_process(active)


func halt() -> void:
	_hold()
	set_physics_process(false)


func finished() -> bool:
	return stage == Stage.DONE


func _physics_process(delta: float) -> void:
	elapsed += delta
	_stage_time += delta
	if elapsed > time_limit or truck.global_basis.y.y < 0.45 or pallet.position.y < -0.4:
		_enter(Stage.FAILED)
		_hold()
		set_physics_process(false)
		return
	match stage:
		Stage.APPROACH:
			_approach()
		Stage.LIFT:
			_pick_up()
		Stage.CARRY:
			_carry()
		Stage.SET_DOWN:
			_set_down()
		Stage.WITHDRAW:
			_withdraw(delta)
		Stage.REPOSITION:
			_reposition()


func _approach() -> void:
	if _stage_time < 0.5 + pause:
		return
	_lane_x = plan[current].pickup.x
	var distance := truck.position.z - pallet.position.z
	if distance <= FORK_REACH:
		_hold()
		_enter(Stage.LIFT)
	elif _should_yield(-1.0):
		_hold()
	else:
		_move(0.25 if distance < 3.5 else 0.58)


func _pick_up() -> void:
	if _stage_time < 0.6:
		return
	if mast.height < 0.48:
		lift = 1.0
	else:
		lift = 0.0
		if _stage_time > 1.5 and mast.fork_contacts(pallet) and pallet.position.y > 0.15:
			collected = true
			_enter(Stage.CARRY)


func _carry() -> void:
	var bay: Vector3 = plan[current].bay
	var forward: bool = bay.z < plan[current].pickup.z
	_lane_x = bay.x
	if (forward and pallet.position.z <= bay.z + 0.18) or (not forward and pallet.position.z >= bay.z - 0.18):
		_hold()
		_enter(Stage.SET_DOWN)
	elif _should_yield(-1.0 if forward else 1.0):
		_hold()
	elif forward:
		_move(0.22 if pallet.position.z < bay.z + 1.2 else 0.30)
	else:
		_move(-0.53)


func _set_down() -> void:
	if _stage_time < 0.55:
		return
	if mast.height > mast.MIN_HEIGHT:
		lift = -1.0
	else:
		lift = 0.0
		if _stage_time > 1.4:
			_enter(Stage.WITHDRAW)


func _withdraw(delta: float) -> void:
	if _stage_time < 1.6:
		_move(-0.52)
	else:
		_hold()
	if not Delivery.is_ready(pallet, mast, plan[current].bay):
		_settled = 0.0
		return
	_settled += delta
	if _settled < Delivery.SETTLE_TIME:
		return
	if not pallet.cargo_damaged:
		delivered += 1
	current += 1
	_settled = 0.0
	if current < plan.size():
		pallet = pallets[current]
		collected = false
		_enter(Stage.REPOSITION)
		return
	finish_time = elapsed
	_enter(Stage.DONE)
	_hold()
	set_physics_process(false)


## Backs away along the lane, changes to the next pickup's lane once the forks clear it,
## then lines up straight before driving in.
func _reposition() -> void:
	var target: Vector3 = plan[current].pickup
	if truck.position.z >= target.z + LANE_CLEAR:
		_lane_x = target.x
	var run_in := truck.position.z - target.z - FORK_REACH
	var lined_up := absf(truck.position.x - target.x) < 0.06 and absf(_heading()) < 0.04
	if (run_in >= RUN_IN and lined_up) or run_in >= RUN_IN + 6.0:
		_hold()
		_enter(Stage.APPROACH)
	elif _should_yield(1.0):
		_hold()
	else:
		_move(-0.45)


func _should_yield(direction: float) -> bool:
	if blocker != null and _blocked_by(blocker.global_position, direction):
		return true
	if crossing == null:
		return false
	var distance := (Yard.Crossing.CROSS_Z - truck.position.z) * direction
	var near_edge := 1.40 if direction > 0.0 else 1.75
	if collected and direction < 0.0:
		near_edge += 1.0
	if distance <= near_edge or distance > near_edge + 1.40:
		return false
	if crew:
		return crossing.contract_blocks(truck.position.x)
	return crossing.blocks(truck.position.x)


## True when the other truck stands in the way of travel along Z.
func _blocked_by(other: Vector3, direction: float) -> bool:
	var ahead := (other.z - truck.position.z) * direction
	var reach := 3.4 if direction < 0.0 else 2.6
	if direction < 0.0 and collected:
		reach += 1.0
	return ahead > 0.0 and ahead < reach and absf(other.x - truck.position.x) < 1.7


func _heading() -> float:
	var back := truck.global_basis.z
	return atan2(back.x, back.z)


func _move(pedal: float) -> void:
	drive = pedal
	brake = false
	if crew:
		steer = _lane_steer(pedal)


## Rear-wheel steering that brings the front axle onto its lane and holds it there. It aims
## at a point on the lane a short way ahead along the direction of travel.
func _lane_steer(pedal: float) -> float:
	var travel := 1.0 if pedal > 0.0 else -1.0
	var axle := truck.global_position - truck.global_basis.z * FRONT_AXLE
	var offset := _lane_x - axle.x
	var wanted := clampf(atan2(-offset * travel, LOOK_AHEAD if travel > 0.0 else LOOK_BEHIND),
		-MAX_LANE_ANGLE, MAX_LANE_ANGLE)
	var error := wrapf(wanted - _heading(), -PI, PI)
	var gain := FORWARD_GAIN if travel > 0.0 else REVERSE_GAIN
	return clampf(-gain * error * travel, -1.0, 1.0)


func _hold() -> void:
	drive = 0.0
	lift = 0.0
	brake = true


func _enter(next: Stage) -> void:
	stage = next
	_stage_time = 0.0
