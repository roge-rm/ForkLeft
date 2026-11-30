extends Node3D

const Kit := preload("res://art/kit/service_kit.gd")
const HEAD_LAYER := 2
const SKIN := [Color("EAC1A3"), Color("D6A078"), Color("B97E57"), Color("905A3E"), Color("573527")]
const HAIR := [Color("292522"), Color("553728"), Color("BD8B50"), Color("B3A9A0")]
const CLOTH := [Color("34465B"), Color("9D5541"), Color("555F43"), Color("37393E")]
const VEST := [Color("DCD346"), Color("F58432")]
const CHOICES := {
	"skin": ["Light", "Warm", "Tan", "Brown", "Deep"],
	"style": ["Short", "Cropped", "Tied back", "Shaved"],
	"hair": ["Black", "Brown", "Blond", "Grey"],
	"workwear": ["Navy", "Rust", "Olive", "Charcoal"],
	"vest": ["Yellow", "Orange"],
}

var _head: Node3D
var _model: Node3D


static func read_profile(options: ConfigFile) -> Dictionary:
	var profile := {}
	for field: String in CHOICES:
		profile[field] = clampi(int(options.get_value("operator", field, 0)), 0, CHOICES[field].size() - 1)
	return profile


func dress(profile: Dictionary) -> void:
	if _model != null:
		remove_child(_model)
		_model.queue_free()
	_model = Node3D.new()
	add_child(_model)
	var skin: Color = SKIN[profile.skin]
	var hair: Color = HAIR[profile.hair]
	var cloth: Color = CLOTH[profile.workwear]
	var vest: Color = VEST[profile.vest]
	var b := Kit.Builder.new()
	var trousers := cloth.darkened(0.36)
	var boots := Color("2D302F")
	_round(b, Vector3(0, 0.52, 0.20), Vector3(0.34, 0.20, 0.27), trousers)
	_round(b, Vector3(0, 0.73, 0.23), Vector3(0.42, 0.43, 0.26), vest)
	_round(b, Vector3(0, 0.91, 0.23), Vector3(0.19, 0.09, 0.17), cloth)
	_round(b, Vector3(0, 0.968, 0.22), Vector3(0.104, 0.14, 0.11), skin)
	for side: float in [-1.0, 1.0]:
		var knee := Vector3(side * 0.13, 0.52, -0.20)
		var ankle := Vector3(side * 0.145, 0.35, -0.44)
		_limb(b, Vector3(side * 0.105, 0.50, 0.20), knee, 0.087, trousers)
		_limb(b, knee, ankle, 0.068, trousers)
		_round(b, ankle + Vector3(0, -0.026, -0.046), Vector3(0.14, 0.10, 0.25), boots)
		var shoulder := Vector3(side * 0.174, 0.85, 0.22)
		var elbow := Vector3(side * 0.23, 0.67, -0.04)
		var hand := Vector3(-0.124, 0.66, -0.40) if side < 0.0 else Vector3(0.27, 0.655, -0.49)
		_limb(b, shoulder, elbow, 0.069, cloth)
		_limb(b, elbow, hand.lerp(elbow, 0.18), 0.047, cloth)
		_round(b, hand, Vector3(0.083, 0.079, 0.096), skin)
		for z: float in [0.134, 0.328]:
			b.box(Vector3(side * 0.10, 0.77, z), Vector3(0.031, 0.214, 0.026),
				Kit.IVORY, 0.006, Basis(Vector3.RIGHT, 0.15 if z < 0.2 else -0.15))
	b.build(_model, "Workwear")

	_head = Node3D.new()
	_head.position = Vector3(0, 1.067, 0.21)
	_model.add_child(_head)
	var face := Kit.Builder.new()
	_round(face, Vector3.ZERO, Vector3(0.207, 0.254, 0.196), skin)
	_round(face, Vector3(0, -0.021, -0.096), Vector3(0.038, 0.048, 0.048), skin)
	for side: float in [-1.0, 1.0]:
		_round(face, Vector3(side * 0.10, -0.014, 0), Vector3(0.041, 0.058, 0.039), skin)
		_round(face, Vector3(side * 0.044, 0.019, -0.090), Vector3(0.022, 0.017, 0.014), Color("292827"))
	_round(face, Vector3(0, -0.060, -0.086), Vector3(0.047, 0.012, 0.014), skin.darkened(0.28))
	match int(profile.style):
		0:
			_round(face, Vector3(0, 0.075, 0.015), Vector3(0.220, 0.139, 0.208), hair)
			_round(face, Vector3(-0.040, 0.087, -0.053), Vector3(0.149, 0.089, 0.108), hair)
		1:
			_round(face, Vector3(0, 0.086, 0.013), Vector3(0.207, 0.104, 0.195), hair)
		2:
			_round(face, Vector3(0, 0.077, 0.023), Vector3(0.224, 0.139, 0.210), hair)
			_round(face, Vector3(0, -0.009, 0.108), Vector3(0.124, 0.143, 0.129), hair)
			_round(face, Vector3(0, -0.028, 0.160), Vector3(0.078, 0.061, 0.059), vest)
	var features := face.build(_head, "Face")
	for mesh: MeshInstance3D in features.get_children():
		mesh.layers = 1 << (HEAD_LAYER - 1)


func look_back(behind: bool) -> void:
	_head.rotation.y = 1.30 if behind else 0.0


func _round(b: Kit.Builder, at: Vector3, size: Vector3, colour: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 14
	mesh.rings = 8
	b.add(mesh, Transform3D(Basis.from_scale(size), at), colour)


func _limb(b: Kit.Builder, start: Vector3, end: Vector3, radius: float, colour: Color) -> void:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = start.distance_to(end) + radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 5
	var basis := Basis(Quaternion(Vector3.UP, (end - start).normalized()))
	b.add(mesh, Transform3D(basis, (start + end) * 0.5), colour)
