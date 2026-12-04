extends Node3D
## Truck operator: one of the two MPFB bodies (art/blender/operator.py), dressed from the
## saved profile and posed on a truck's seat with the hands on its controls.

const HEAD_LAYER := 2
const MODELS := ["res://art/models/operator_man.glb", "res://art/models/operator_woman.glb"]
const SKIN := [Color("EAC1A3"), Color("D6A078"), Color("B97E57"), Color("905A3E"), Color("573527")]
const HAIR := [Color("292522"), Color("553728"), Color("BD8B50"), Color("B3A9A0")]
const CLOTH := [Color("34465B"), Color("9D5541"), Color("555F43"), Color("37393E")]
const VEST := [Color("DCD346"), Color("F58432")]
## Saved as indices, so new entries only go on the end of a list.
const CHOICES := {
	"body": ["Man", "Woman"],
	"skin": ["Light", "Warm", "Tan", "Brown", "Deep"],
	"style": ["Short", "Cropped", "Tied back", "Shaved", "Long", "Bob"],
	"hair": ["Black", "Brown", "Blond", "Grey"],
	"facial": ["None", "Stubble", "Short beard", "Moustache"],
	"headwear": ["None", "Hard hat", "Cap"],
	"glasses": ["None", "Safety"],
	"workwear": ["Navy", "Rust", "Olive", "Charcoal"],
	"vest": ["Yellow", "Orange"],
}
## Feature sliders, saved as -1..1, each driving a pair of shape keys on every mesh.
const FEATURES := {
	"build": ["build_slim", "build_heavy"],
	"face": ["face_narrow", "face_wide"],
	"jaw": ["jaw_narrow", "jaw_wide"],
	"cheeks": ["cheeks_hollow", "cheeks_full"],
	"nose": ["nose_small", "nose_large"],
	"eyes": ["eyes_small", "eyes_large"],
	"brow": ["brow_low", "brow_high"],
	"lips": ["lips_thin", "lips_full"],
}
const STYLES := ["Hair_Short", "Hair_Cropped", "Hair_TiedBack", "Hair_Shaved", "Hair_Long", "Hair_Bob"]
const FACIAL := ["", "Stubble", "Beard_Short", "Moustache"]
const HEADWEAR := ["", "HardHat", "Cap"]
const BODY_ITEMS := ["Body", "Head", "Shirt", "Trousers", "Boots", "Vest"]
const WALK_JOINTS := ["pelvis", "spine_02", "upperarm_l", "upperarm_r", "thigh_l",
	"calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]
const STANCE_FRACTION := 0.58
## Furthest the hips slide forward and the back leans, in metres and degrees, when a
## smaller body reaches for the controls.
const MAX_SLIDE := 0.08
const MAX_LEAN := 30.0
## Pole for the elbows from each shoulder, as side * x: out, down and back.
const ELBOW_POLE := Vector3(0.35, -0.45, 0.25)
## Pose, steering wheel and right-hand control for each truck, keyed by Truck profile
## index (scripts/truck.gd), in the operator frame truck_art.gd puts it in. The wheels and
## levers come from the art/blender truck scripts.
## pose: "seated" or "standing", the glb's actions.
## wheel: centre, column tilt about x, rim radius, and either a clock angle on the rim for
## the left hand (radians from 12 o'clock, negative to the left) or "knob" for the spinner.
## control: grip point on top of a lever knob or joystick, and the lever's axis.
## To reach them: lean, degrees the back leans forward; slide, metres the hips move forward
## on the cushion; shrug, degrees the shoulders come forward.
const LPG_CAB := {
	"pose": "seated",
	"wheel": [Vector3(0, 0.625, -0.405), 0.86, 0.15, -1.75],
	"control": [Vector3(0.2175, 0.645, -0.455), Vector3(0, 0.652, 0.758)],
	"lean": 16.0, "slide": 0.04, "shrug": 12.0,
}
const SEATS := {
	0: LPG_CAB,  # Counterbalance
	1: {  # Compact
		"pose": "seated",
		"wheel": [Vector3(0, 0.635, -0.40), 0.86, 0.14, -1.75],
		"control": [Vector3(0.215, 0.637, -0.427), Vector3(0, 0.652, 0.758)],
		"lean": 16.0, "slide": 0.04, "shrug": 12.0,
	},
	2: {  # Mini Electric
		"pose": "seated",
		"wheel": [Vector3(0, 0.62, -0.388), 0.90, 0.135, -1.75],
		"control": [Vector3(0.2625, 0.622, -0.467), Vector3(0, 0.878, 0.479)],
		"lean": 16.0, "slide": 0.04, "shrug": 12.0,
	},
	3: {  # Reach truck, standing sideways: tiller on the cowl at the left hand, control
		# handle grip at the right (reach.py TILLER and HANDLE).
		"pose": "standing",
		"wheel": [Vector3(-0.184, 0.823, -0.319), 0.20, 0.09, "knob"],
		"control": [Vector3(0.18, 0.845, -0.25), Vector3.UP],
	},
	4: LPG_CAB,  # Pneumatic Diesel, cab moved with its seat
	5: LPG_CAB,  # Rough-terrain Heavy
	6: LPG_CAB,  # Rough-terrain Nimble
	7: {  # Stand-up, feet on the floor plate at (0, -0.21, 0.33) in the truck, facing the forks
		"pose": "standing",
		# Tiller disc from stand_up.py, centre moved so the spinner lands on its knob.
		"wheel": [Vector3(-0.191, 0.866, -0.416), 0.42, 0.085, "knob"],
		"control": [Vector3(0.13, 0.87, -0.33), Vector3.UP],
	},
}

var _model: Node3D
var _skeleton: Skeleton3D
var _scene: PackedScene
var _poses := {}
var _materials := {}
var _body := -1
var _shown: Array[String] = []
var _seat := 0
var _looking_back := false
## Neck and head poses before look_back turns them.
var _neck_rest := Quaternion.IDENTITY
var _head_rest := Quaternion.IDENTITY
var _walk_bones := {}
var _walk_rest := {}
var _walk_feet := {}
var _walk_hips := Vector3.ZERO
var _walk_direction := Vector3.FORWARD
var _walk_phase := 0.0
var _walk_weight := 0.0
var _carry_left := false


static func read_profile(options: ConfigFile) -> Dictionary:
	var profile := {}
	if options.has_section("operator"):
		for field: String in options.get_section_keys("operator"):
			profile[field] = options.get_value("operator", field)
	return normalise_profile(profile)


static func normalise_profile(values: Dictionary) -> Dictionary:
	var profile := {}
	for field: String in CHOICES:
		profile[field] = clampi(int(values.get(field, 0)), 0, CHOICES[field].size() - 1)
	for field: String in FEATURES:
		profile[field] = clampf(float(values.get(field, 0.0)), -1.0, 1.0)
	return profile


func body_index() -> int:
	return _body


func dress(profile: Dictionary) -> void:
	var body: int = profile.body
	var shown := _items(profile)
	if _model == null or body != _body or shown != _shown:
		_build(body, shown)
	_paint(profile, shown)
	_shape(profile, shown)


## Workwear in a firm's own colour, after dress().
func recolour(workwear: Color) -> void:
	if _materials.has("workwear"):
		_materials.workwear.albedo_color = workwear
	if _materials.has("trousers"):
		_materials.trousers.albedo_color = workwear.darkened(0.36)


## Seated or standing in truck profile `truck`, hands on its wheel and controls.
func seat(truck: int) -> void:
	_seat = truck
	if _skeleton != null:
		_pose()


## Standing pose with the hands forward at waist height, off any truck.
func stand() -> void:
	_seat = -1
	if _skeleton != null:
		_pose()


## Sets one paint surface ("hat", "vest", "workwear" and so on), after dress().
func tint(surface: String, colour: Color) -> void:
	if _materials.has(surface):
		_materials[surface].albedo_color = colour


## Sets up a standing worker. Only the truck driver uses the cab's hidden head layer.
func stand_worker(carry_left := false) -> void:
	stand()
	_carry_left = carry_left
	for mesh: MeshInstance3D in _skeleton.get_children():
		mesh.layers = 1
	for side: float in [-1.0, 1.0]:
		if side < 0.0 and carry_left:
			continue
		var suffix := "_l" if side < 0.0 else "_r"
		var shoulder := _global(_skeleton.find_bone("upperarm" + suffix)).origin
		var elbow := _global(_skeleton.find_bone("lowerarm" + suffix)).origin
		var wrist := _global(_skeleton.find_bone("hand" + suffix)).origin
		var reach := shoulder.distance_to(elbow) + elbow.distance_to(wrist)
		var palm := shoulder + Vector3(side * 0.055, -reach * 0.94, -0.04)
		_reach(side, palm, Vector3.DOWN, Vector3.LEFT * side)
	for joint: String in WALK_JOINTS:
		var bone := _skeleton.find_bone(joint)
		_walk_bones[joint] = bone
		_walk_rest[bone] = _skeleton.get_bone_pose_rotation(bone)
	for name: String in ["foot_l", "foot_r"]:
		var foot: int = _walk_bones[name]
		_walk_feet[foot] = _global(foot)
	_walk_hips = _skeleton.get_bone_pose_position(_walk_bones.pelvis)
	reset_walk()


func reset_walk() -> void:
	_walk_direction = Vector3.FORWARD
	_walk_phase = 0.0
	_walk_weight = 0.0
	_restore_walk_pose()


## Advance the foot cycle by the distance covered since the last physics tick.
## `motion` is in the worker's local frame, including sideways steps.
func walk_step(motion: Vector3, delta: float) -> void:
	var distance := motion.length()
	var moving := distance > 0.00001
	if not moving and _walk_weight <= 0.0:
		return
	if moving:
		var heading := motion / distance
		_walk_direction = _walk_direction.lerp(heading, minf(1.0, delta * 14.0)) if _walk_weight > 0.0 else heading
	var direction := _walk_direction.normalized()
	var sideways := absf(direction.x)
	var stride_length := lerpf(1.16, 0.84, sideways)
	_walk_phase = fposmod(_walk_phase + distance / stride_length, 1.0)
	_walk_weight = move_toward(_walk_weight, 1.0 if moving else 0.0, delta * 7.0)
	_restore_walk_pose()
	if _walk_weight <= 0.0:
		return
	var sway := sin(_walk_phase * TAU)
	var rise := sin(_walk_phase * TAU * 2.0)
	var hips := Vector3(-sway * 0.022, -0.051 + rise * 0.015, 0) * _walk_weight
	_skeleton.set_bone_pose_position(_walk_bones.pelvis, _walk_hips + hips)
	_turn(_walk_bones.spine_02, Vector3.UP, sway * 0.11 * _walk_weight * (1.0 - sideways))
	for side: float in [-1.0, 1.0]:
		var suffix := "_l" if side < 0.0 else "_r"
		var phase := fposmod(_walk_phase + (0.5 if side > 0.0 else 0.0), 1.0)
		_walk_foot(suffix, direction, stride_length, phase)
		if side > 0.0 or not _carry_left:
			var arm := cos(phase * TAU) * _walk_weight * (0.19 if _carry_left else 0.30)
			_turn(_walk_bones["upperarm" + suffix], Vector3.RIGHT, arm * direction.z)
			_turn(_walk_bones["upperarm" + suffix], Vector3.BACK, arm * direction.x * 0.5)


func _restore_walk_pose() -> void:
	if _walk_bones.is_empty():
		return
	for bone: int in _walk_rest:
		_skeleton.set_bone_pose_rotation(bone, _walk_rest[bone])
	_skeleton.set_bone_pose_position(_walk_bones.pelvis, _walk_hips)


func _walk_foot(suffix: String, direction: Vector3, stride_length: float, phase: float) -> void:
	var thigh: int = _walk_bones["thigh" + suffix]
	var calf: int = _walk_bones["calf" + suffix]
	var foot: int = _walk_bones["foot" + suffix]
	var rest: Transform3D = _walk_feet[foot]
	# During stance the foot moves back at walking speed. It lifts on the return.
	var swing := clampf(inverse_lerp(STANCE_FRACTION, 1.0, phase), 0.0, 1.0)
	var travel := lerpf(1.0, -1.0, minf(phase / STANCE_FRACTION, 1.0))
	if swing > 0.0:
		travel = lerpf(-1.0, 1.0, smoothstep(0.0, 1.0, swing))
	var half_stride := stride_length * STANCE_FRACTION * 0.5
	# Limit the sideways reach so ankles stay on their own side when shuffling.
	var offset := Vector3(direction.x * minf(half_stride, absf(rest.origin.x) * 0.78),
		0.0, direction.z * half_stride) * travel
	offset.y = sin(swing * PI) * 0.10
	_place_foot(thigh, calf, foot, rest.origin + offset * _walk_weight, rest.basis)


func _place_foot(thigh: int, calf: int, foot: int, target: Vector3, foot_basis: Basis) -> void:
	var upper := _global(thigh)
	var lower := _global(calf)
	var upper_leg := lower.origin - upper.origin
	var lower_leg := _global(foot).origin - lower.origin
	var a := upper_leg.length()
	var b := lower_leg.length()
	var line := target - upper.origin
	var along := line.normalized()
	var length := clampf(line.length(), absf(a - b) + 0.001, a + b - 0.001)
	var along_knee := (a * a + length * length - b * b) / (2.0 * length)
	var bend := (Vector3.FORWARD - along * along.dot(Vector3.FORWARD)).normalized()
	var knee := along * along_knee + bend * sqrt(maxf(0.0, a * a - along_knee * along_knee))
	var thigh_turn := _arc(upper_leg, knee)
	var thigh_basis := Basis(thigh_turn) * upper.basis
	var calf_basis := Basis(_arc(thigh_turn * lower_leg, along * length - knee)) * Basis(thigh_turn) * lower.basis
	var pelvis := _global(_skeleton.get_bone_parent(thigh)).basis
	_skeleton.set_bone_pose_rotation(thigh, (pelvis.inverse() * thigh_basis).get_rotation_quaternion())
	_skeleton.set_bone_pose_rotation(calf, (thigh_basis.inverse() * calf_basis).get_rotation_quaternion())
	_skeleton.set_bone_pose_rotation(foot, (calf_basis.inverse() * foot_basis).get_rotation_quaternion())


## A bone's position in this node's frame, for hanging props on the posed body.
func bone_point(bone: String) -> Vector3:
	if _skeleton == null or _skeleton.find_bone(bone) < 0:
		return Vector3.ZERO
	var frame := Transform3D.IDENTITY
	var node: Node = _skeleton
	while node != self:
		frame = (node as Node3D).transform * frame
		node = node.get_parent()
	return frame * _global(_skeleton.find_bone(bone)).origin


func look_back(behind: bool) -> void:
	_looking_back = behind
	if _skeleton == null:
		return
	var neck := _skeleton.find_bone("neck_01")
	var head := _skeleton.find_bone("head")
	_skeleton.set_bone_pose_rotation(neck, _neck_rest)
	_skeleton.set_bone_pose_rotation(head, _head_rest)
	if behind:
		_turn(neck, Vector3.UP, 0.45)
		_turn(head, Vector3.UP, 0.85)


func _items(profile: Dictionary) -> Array[String]:
	var shown: Array[String] = []
	shown.assign(BODY_ITEMS)
	shown.append(STYLES[profile.style])
	if profile.body == 0 and profile.facial > 0:
		shown.append(FACIAL[profile.facial])
	if profile.headwear > 0:
		shown.append(HEADWEAR[profile.headwear])
	if profile.glasses > 0:
		shown.append("Glasses")
	return shown


func _build(body: int, shown: Array[String]) -> void:
	if _model != null:
		remove_child(_model)
		_model.queue_free()
	# Only the chosen body stays loaded.
	if body != _body or _scene == null:
		_scene = load(MODELS[body])
	_body = body
	_shown = shown
	_model = _scene.instantiate()
	_model.name = "Model"
	var player: AnimationPlayer = _model.get_node("AnimationPlayer")
	for pose: String in ["seated", "standing"]:
		_poses[pose] = player.get_animation(pose)
	player.free()
	_skeleton = _model.get_node("Skeleton/Skeleton3D")
	_materials.clear()
	for mesh: MeshInstance3D in _skeleton.get_children():
		if not mesh.name in shown:
			mesh.free()
			continue
		if not mesh.name in ["Body", "Shirt", "Trousers", "Boots", "Vest"]:
			mesh.layers = 1 << (HEAD_LAYER - 1)
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(surface)
			if not _materials.has(source.resource_name):
				_materials[source.resource_name] = source.duplicate()
			mesh.set_surface_override_material(surface, _materials[source.resource_name])
	add_child(_model)
	_pose()


func _paint(profile: Dictionary, shown: Array[String]) -> void:
	var hair: Color = HAIR[profile.hair]
	var cloth: Color = CLOTH[profile.workwear]
	var colours := {
		"skin": SKIN[profile.skin],
		"hair": hair,
		"stubble": hair.darkened(0.3),
		"workwear": cloth,
		"trousers": cloth.darkened(0.36),
		"vest": VEST[profile.vest],
		# Hard hat in the vest colour, cap in the workwear colour.
		"hat": VEST[profile.vest] if "HardHat" in shown else cloth,
	}
	for surface: String in colours:
		if _materials.has(surface):
			_materials[surface].albedo_color = colours[surface]


func _shape(profile: Dictionary, shown: Array[String]) -> void:
	var hat := "HardHat" in shown or "Cap" in shown
	for mesh: MeshInstance3D in _skeleton.get_children():
		for field: String in FEATURES:
			var weight: float = profile[field]
			mesh.set_blend_shape_value(mesh.find_blend_shape_by_name(FEATURES[field][0]), maxf(-weight, 0.0))
			mesh.set_blend_shape_value(mesh.find_blend_shape_by_name(FEATURES[field][1]), maxf(weight, 0.0))
		var under_hat := mesh.find_blend_shape_by_name("under_hat")
		if under_hat >= 0:
			mesh.set_blend_shape_value(under_hat, 1.0 if hat else 0.0)


func _pose() -> void:
	var cab: Dictionary = SEATS.get(_seat, {"pose": "standing"} if _seat < 0 else LPG_CAB)
	# A smaller body leans further until its hands reach, within limits.
	var extra := 0.0
	for attempt in 3:
		var short := _fit(cab, extra)
		if short < 0.01:
			break
		extra += short
	_walk_bones.clear()
	_walk_rest.clear()
	_walk_feet.clear()
	_neck_rest = _skeleton.get_bone_pose_rotation(_skeleton.find_bone("neck_01"))
	_head_rest = _skeleton.get_bone_pose_rotation(_skeleton.find_bone("head"))
	look_back(_looking_back)


## Poses the body for `cab`, moving the shoulders `extra` metres further forward than its
## settings, and returns how far the hands still fall short.
func _fit(cab: Dictionary, extra: float) -> float:
	_skeleton.reset_bone_poses()
	var anim: Animation = _poses[cab.pose]
	for track in anim.get_track_count():
		var bone := _skeleton.find_bone(str(anim.track_get_path(track).get_concatenated_subnames()))
		if bone < 0:
			continue
		match anim.track_get_type(track):
			Animation.TYPE_POSITION_3D:
				_skeleton.set_bone_pose_position(bone, anim.track_get_key_value(track, 0))
			Animation.TYPE_ROTATION_3D:
				_skeleton.set_bone_pose_rotation(bone, anim.track_get_key_value(track, 0))
			Animation.TYPE_SCALE_3D:
				_skeleton.set_bone_pose_scale(bone, anim.track_get_key_value(track, 0))
	var slide: float = cab.get("slide", 0.0)
	var more_slide := clampf(extra * 0.4, 0.0, maxf(MAX_SLIDE - slide, 0.0))
	# About 0.33 m from the lower spine to the shoulders.
	var lean: float = cab.get("lean", 0.0)
	lean = minf(lean + rad_to_deg((extra - more_slide) / 0.33), maxf(lean, MAX_LEAN))
	_lean(lean, slide + more_slide, cab.get("shrug", 0.0))
	var short := 0.0
	if cab.has("wheel"):
		var wheel: Array = cab.wheel
		var grip := _wheel_grip(wheel[0], wheel[1], wheel[2], wheel[3])
		short = _reach(-1.0, grip[0], grip[1], grip[2])
	if cab.has("control"):
		var control: Array = cab.control
		var axis: Vector3 = control[1]
		short = maxf(short, _reach(1.0, control[0] + axis * 0.04, Vector3(-0.15, axis.z, -axis.y), -axis))
	return short


## Hips forward by `slide`, back forward by `degrees` over the spine with the head kept
## level, and the shoulders forward by `shrug` degrees.
func _lean(degrees: float, slide: float, shrug: float) -> void:
	var pelvis := _skeleton.find_bone("pelvis")
	_skeleton.set_bone_pose_position(pelvis, _skeleton.get_bone_pose_position(pelvis) + Vector3.FORWARD * slide)
	var angle := deg_to_rad(degrees)
	for bone: String in ["spine_01", "spine_02", "spine_03"]:
		_turn(_skeleton.find_bone(bone), Vector3.RIGHT, -angle / 3.0)
	_turn(_skeleton.find_bone("neck_01"), Vector3.RIGHT, angle * 0.5)
	_turn(_skeleton.find_bone("head"), Vector3.RIGHT, angle * 0.5)
	_turn(_skeleton.find_bone("clavicle_l"), Vector3.UP, -deg_to_rad(shrug))
	_turn(_skeleton.find_bone("clavicle_r"), Vector3.UP, deg_to_rad(shrug))


## Palm point, finger direction and palm normal for the left hand on a steering wheel.
func _wheel_grip(centre: Vector3, tilt: float, radius: float, at: Variant) -> Array:
	var axis := Vector3(0, cos(tilt), sin(tilt))
	var top := Vector3(0, sin(tilt), -cos(tilt))
	if at is String:
		# Spinner knob, as common.py's steering_wheel places it; palm down on top.
		var knob := centre + Vector3(radius / 1.4, 0.03 * axis.y - radius / 1.4 * top.y,
			0.03 * axis.z - radius / 1.4 * top.z)
		return [knob + axis * 0.045, Vector3(0.2, 0, -1), Vector3(0, -1, 0)]
	# On the rim from the driver's side, fingers out and forward over the outer edge.
	var out := top * cos(at) + Vector3.RIGHT * sin(at)
	var rim := centre + out * radius
	return [rim + axis * 0.03 - out * 0.03, out + Vector3(0, -0.2, -1), -axis]


## Two-bone arm solve so the palm lands on `palm`, then the hand turned so the fingers run
## along `forward` with the palm facing `down`. Done once per pose, so nothing runs per frame.
## Returns how far the wrist falls short of its target.
func _reach(side: float, palm: Vector3, forward: Vector3, down: Vector3) -> float:
	var s := "_l" if side < 0.0 else "_r"
	var upper := _skeleton.find_bone("upperarm" + s)
	var lower := _skeleton.find_bone("lowerarm" + s)
	var hand := _skeleton.find_bone("hand" + s)
	# Hand frame at rest: wrist to middle knuckle, and index to pinky knuckle.
	var wrist_rest := _skeleton.get_bone_global_rest(hand)
	var middle := _skeleton.get_bone_global_rest(_skeleton.find_bone("middle_01" + s)).origin
	var across := _skeleton.get_bone_global_rest(_skeleton.find_bone("pinky_01" + s)).origin \
		- _skeleton.get_bone_global_rest(_skeleton.find_bone("index_01" + s)).origin
	var rest_forward := middle - wrist_rest.origin
	var rest_down := (rest_forward.cross(across) * side).normalized()
	var rest_palm := wrist_rest.origin.lerp(middle, 0.7) + rest_down * 0.02
	var palm_offset := wrist_rest.basis.orthonormalized().inverse() * (rest_palm - wrist_rest.origin)
	forward = forward.normalized()
	down = (down - forward * down.dot(forward)).normalized()
	var hand_basis := _frame(forward, forward.cross(down) * -side) * _frame(rest_forward, across).inverse() \
		* wrist_rest.basis.orthonormalized()
	var target := palm - hand_basis * palm_offset

	var upper_pose := _global(upper)
	var lower_pose := _global(lower)
	var shoulder := upper_pose.origin
	var elbow := lower_pose.origin
	var wrist := _global(hand).origin
	var upper_length := shoulder.distance_to(elbow)
	var lower_length := elbow.distance_to(wrist)
	var line := target - shoulder
	var reach := clampf(line.length(), absf(upper_length - lower_length) + 0.001, upper_length + lower_length - 0.001)
	var along := line.normalized()
	var pole := ELBOW_POLE * Vector3(side, 1, 1)
	var bend := (pole - along * pole.dot(along)).normalized()
	var a := (upper_length * upper_length + reach * reach - lower_length * lower_length) / (2.0 * reach)
	var new_elbow := shoulder + along * a + bend * sqrt(maxf(upper_length * upper_length - a * a, 0.0))
	var new_wrist := shoulder + along * reach
	var upper_turn := _arc(elbow - shoulder, new_elbow - shoulder)
	var upper_basis := Basis(upper_turn) * upper_pose.basis
	var lower_from := upper_turn * (wrist - elbow)
	var lower_turn := _arc(lower_from, new_wrist - new_elbow)
	var lower_basis := Basis(lower_turn) * Basis(upper_turn) * lower_pose.basis
	# Most of the wrist's twist goes into the forearm roll so the wrist skin doesn't wring.
	var forearm := (lower_basis.inverse() * (new_wrist - new_elbow)).normalized()
	var wrist_turn := (lower_basis.inverse() * hand_basis).get_rotation_quaternion()
	if wrist_turn.w < 0.0:
		wrist_turn = -wrist_turn
	var twist := forearm * Vector3(wrist_turn.x, wrist_turn.y, wrist_turn.z).dot(forearm)
	var roll := Quaternion(twist.x, twist.y, twist.z, wrist_turn.w)
	if roll.length() > 0.000001:
		lower_basis = lower_basis * Basis(Quaternion.IDENTITY.slerp(roll.normalized(), 0.7))
	var clavicle := _global(_skeleton.get_bone_parent(upper)).basis
	_skeleton.set_bone_pose_rotation(upper, (clavicle.inverse() * upper_basis).get_rotation_quaternion())
	_skeleton.set_bone_pose_rotation(lower, (upper_basis.inverse() * lower_basis).get_rotation_quaternion())
	_skeleton.set_bone_pose_rotation(hand, (lower_basis.inverse() * hand_basis).get_rotation_quaternion())
	return maxf(line.length() - upper_length - lower_length, 0.0)


## Turns a bone by `angle` about `axis` in the skeleton frame, round its own joint.
func _turn(bone: int, axis: Vector3, angle: float) -> void:
	var parent := _global(_skeleton.get_bone_parent(bone)).basis.orthonormalized()
	var local := Basis(_skeleton.get_bone_pose_rotation(bone))
	var turned := parent.inverse() * Basis(axis, angle) * parent * local
	_skeleton.set_bone_pose_rotation(bone, turned.get_rotation_quaternion())


## Bone pose in the skeleton frame, from the poses set so far.
func _global(bone: int) -> Transform3D:
	var pose := Transform3D.IDENTITY
	while bone >= 0:
		pose = _skeleton.get_bone_pose(bone) * pose
		bone = _skeleton.get_bone_parent(bone)
	return pose


static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	from = from.normalized()
	to = to.normalized()
	if from.cross(to).length() < 0.00001:
		return Quaternion.IDENTITY
	return Quaternion(from, to)


static func _frame(a: Vector3, b: Vector3) -> Basis:
	a = a.normalized()
	b = (b - a * b.dot(a)).normalized()
	return Basis(a, b, a.cross(b))
