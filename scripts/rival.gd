extends Node3D

const Delivery := preload("res://scripts/delivery.gd")
const TruckScene := preload("res://scenes/truck.tscn")
const PalletScene := preload("res://scenes/pallet.tscn")
const Yard := preload("res://scripts/workyard.gd")
const Kit := preload("res://art/kit/service_kit.gd")

enum Stage { IDLE, APPROACH, LIFT, CARRY, SET_DOWN, WITHDRAW, DONE, FAILED }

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
var _stage_time := 0.0
var _settled := 0.0


func _ready() -> void:
	truck = TruckScene.instantiate()
	truck.controls_path = NodePath("..")
	truck.position = Yard.RIVAL_START
	# Cream enamel with an ink cap so the rival reads apart from the player's yellow truck.
	var art := truck.get_node("TruckArt")
	art.enamel = Kit.ENAMEL_CREAM
	art.cap = Kit.INK
	add_child(truck)
	mast = truck.get_node("MastMount")
	var badge := Kit.label("RIVAL", 0.23, Kit.INK, false, false, false)
	badge.outline_size = 10
	badge.outline_modulate = Kit.IVORY
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.position = Vector3(0, 1.82, 0)
	truck.add_child(badge)
	pallet = PalletScene.instantiate()
	pallet.mass = Yard.LOAD_MASS
	pallet.position = Yard.RIVAL_PICKUP + Vector3.UP * 0.002
	add_child(pallet)
	reset(false)


func reset(active: bool) -> void:
	_hold()
	steer = 0.0
	tilt = 0.0
	mast.reset()
	Delivery.reset_body(truck, Yard.RIVAL_START, not active)
	truck.rear_angle = 0.0
	Delivery.reset_body(pallet, Yard.RIVAL_PICKUP + Vector3.UP * 0.002, not active)
	pallet.tine_contact = false
	pallet.tine_truck = null
	elapsed = 0.0
	finish_time = 0.0
	collected = false
	_settled = 0.0
	_enter(Stage.APPROACH if active else Stage.IDLE)
	set_physics_process(active)


func halt() -> void:
	_hold()
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	elapsed += delta
	_stage_time += delta
	if elapsed > 90.0 or truck.global_basis.y.y < 0.45 or pallet.position.y < -0.4:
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


func _approach() -> void:
	if _stage_time < 0.5:
		return
	var distance := truck.position.z - pallet.position.z
	if distance <= 1.67:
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
	if pallet.position.z >= Yard.RIVAL_BAY.z - 0.18:
		_hold()
		_enter(Stage.SET_DOWN)
	elif _should_yield(1.0):
		_hold()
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
	if not Delivery.is_ready(pallet, mast, Yard.RIVAL_BAY):
		_settled = 0.0
		return
	_settled += delta
	if _settled >= Delivery.SETTLE_TIME:
		finish_time = elapsed
		_enter(Stage.DONE)
		_hold()
		set_physics_process(false)


func _should_yield(direction: float) -> bool:
	var distance := (Yard.Crossing.CROSS_Z - truck.position.z) * direction
	var near_edge := 1.40 if direction > 0.0 else 1.75
	if distance <= near_edge or distance > near_edge + 1.40:
		return false
	return crossing.blocks(truck.position.x)


func _move(pedal: float) -> void:
	drive = pedal
	brake = false


func _hold() -> void:
	drive = 0.0
	lift = 0.0
	brake = true


func _enter(next: Stage) -> void:
	stage = next
	_stage_time = 0.0
