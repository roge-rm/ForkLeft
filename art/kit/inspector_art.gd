extends Node3D
## Safety inspector: the operator body standing in a hi-vis vest and white hard hat, with a
## clipboard in the left hand. walk() swings the legs; the node's -Z is the way they face.

const Operator := preload("res://art/kit/operator_art.gd")
const Kit := preload("res://art/kit/service_kit.gd")
const PROFILE := {"body": 1, "skin": 1, "style": 2, "hair": 1, "headwear": 1, "glasses": 1, "workwear": 3,
	"vest": 0, "build": 0.2, "face": 0.1}
const HI_VIS := Color("D9E23C")
const HAT := Color("F2F0E8")
const BOARD := Color("8C6B47")
const PAPER := Color("F4F1E6")

var _operator: Operator
var _phase := 0.0


func _ready() -> void:
	_operator = Operator.new()
	_operator.name = "Operator"
	add_child(_operator)
	_operator.dress(Operator.normalise_profile(PROFILE))
	_operator.tint("vest", HI_VIS)
	_operator.tint("hat", HAT)
	_operator.stand()
	_clipboard()


## Moves the legs on by `distance` metres walked, or settles them when it is zero.
func walk(distance: float) -> void:
	if _operator == null:
		return
	if distance <= 0.0:
		_phase = 0.0
		_operator.stride(0.0, 0.0)
		return
	# About 0.7 m a step, one step per half turn.
	_phase = fmod(_phase + distance / 0.7 * PI, TAU)
	_operator.stride(_phase, 1.0)


## A clipboard held flat-ish in the left hand, tilted up towards the face.
func _clipboard() -> void:
	var hand := _operator.bone_point("hand_l")
	var art := Kit.Builder.new()
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(-55.0))
	art.box(Vector3.ZERO, Vector3(0.23, 0.31, 0.012), BOARD, 0.0)
	art.box(Vector3(0, -0.015, 0.008), Vector3(0.2, 0.25, 0.004), PAPER, 0.0)
	for row: int in 4:
		art.box(Vector3(-0.01, 0.05 - row * 0.045, 0.011), Vector3(0.15, 0.006, 0.002), Kit.INK_LIGHT, 0.0)
	art.box(Vector3(0, 0.14, 0.012), Vector3(0.08, 0.035, 0.014), Kit.STEEL, 0.0)
	var board := art.build(self, "Clipboard")
	board.transform = Transform3D(tilt, hand + Vector3(0.04, 0.02, -0.08))
