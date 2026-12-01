extends RefCounted

const Kit := preload("res://art/kit/service_kit.gd")

const APPROACH_START := 2.20
const RAMP_START := 3.4
const DECK_START := 6.3
const DECK_END := 10.9
const DECK_HEIGHT := 0.44
const WEST := 24.5
const EAST := 35.5
const SHOULDER := 0.65
const STEP := 0.50


static func build(parent: Node3D) -> Node3D:
	var apron := Node3D.new()
	apron.name = "RaisedTransferApron"
	parent.add_child(apron)
	_strip(apron, "BrokenPaving", APPROACH_START, RAMP_START, Color("514f4a"), true)
	_strip(apron, "WetRamp", RAMP_START, DECK_START, Color("54595a"), true)
	_strip(apron, "TransferDeck", DECK_START, DECK_END, Color("8a8580"), false)

	var paint := Kit.Builder.new()
	for x: float in [WEST + 0.18, EAST - 0.18]:
		var first := Vector3(x, 0.022, RAMP_START)
		var crest := Vector3(x, DECK_HEIGHT + 0.009, DECK_START)
		paint.stripe(first, crest, 0.085, Kit.ENAMEL, 0.003)
		paint.stripe(crest, Vector3(x, crest.y, DECK_END - 0.14), 0.085, Kit.ENAMEL, 0.003)
	for i: int in 16:
		var x := WEST + 0.65 + i * 0.64
		paint.stripe(Vector3(x, DECK_HEIGHT + 0.006, 10.35),
			Vector3(x + 0.29, DECK_HEIGHT + 0.006, 10.67), 0.105, Kit.ENAMEL, 0.003)
	var sign_at := Vector3(WEST - 0.56, 0.87, RAMP_START + 0.4)
	paint.box(sign_at - Vector3.UP * 0.44, Vector3(0.055, 0.88, 0.055), Kit.STEEL)
	paint.box(sign_at, Vector3(1.06, 0.37, 0.065), Kit.INK, Kit.LIGHT)
	paint.build(apron, "ApronMarkings", false)
	var sign := Kit.label("WET RAMP", 0.15, Kit.IVORY, false, false, false)
	sign.position = sign_at - Vector3.BACK * 0.036
	sign.rotation.y = PI
	apron.add_child(sign)
	return apron


static func _strip(apron: Node3D, label: String, start: float, end: float, colour: Color, wet: bool) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("wet_paving", wet)
	var contact := PhysicsMaterial.new()
	contact.friction = 0.32 if wet else 0.72
	body.physics_material_override = contact

	var mesh_tool := SurfaceTool.new()
	mesh_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := ceili((end - start) / STEP)
	var columns := roundi((EAST - WEST) / STEP)
	for row: int in rows:
		for column: int in range(-1, columns + 1):
			var a := _point(column, row, columns, rows, start, end)
			var b := _point(column + 1, row, columns, rows, start, end)
			var c := _point(column, row + 1, columns, rows, start, end)
			var d := _point(column + 1, row + 1, columns, rows, start, end)
			for vertex: Vector3 in [a, b, c, b, d, c]:
				mesh_tool.add_vertex(vertex)
	mesh_tool.generate_normals()
	var mesh := mesh_tool.commit()
	var skin := Kit.floor_material(colour, 6.0 if not wet else 20.0)
	skin.set_shader_parameter("mottle", 0.17 if wet else 0.06)
	skin.set_shader_parameter("trowel", 0.0 if wet else 0.012)
	skin.set_shader_parameter("roughness", 0.51 if wet else 0.88)
	mesh.surface_set_material(0, skin)

	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(model)
	var collider := CollisionShape3D.new()
	collider.shape = mesh.create_trimesh_shape()
	body.add_child(collider)
	apron.add_child(body)


static func _point(column: int, row: int, columns: int, rows: int, start: float, end: float) -> Vector3:
	var z := lerpf(start, end, float(row) / rows)
	var x := WEST + column * STEP
	var height := lerpf(0.013, DECK_HEIGHT, clampf(inverse_lerp(RAMP_START, DECK_START, z), 0.0, 1.0))
	if column < 0 or column > columns:
		x = WEST - SHOULDER if column < 0 else EAST + SHOULDER
		height = 0.006
	elif start < RAMP_START and row > 0 and row < rows:
		# Low ridges of lifted paving across the approach.
		height += 0.04 + 0.033 * sin(float(column * 17 + row * 7))
	return Vector3(x, height, z)
