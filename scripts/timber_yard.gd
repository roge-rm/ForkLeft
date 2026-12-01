extends Node3D

const Timber := preload("res://art/kit/timber.gd")
const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const Props := preload("res://scripts/scenery_props.gd")
const Ground := preload("res://art/shaders/yard_ground.gdshader")
const Warehouse := preload("res://scripts/warehouse.gd")

const SHED := Vector3(-12.5, 0, 7.0)
const BUNKERS := [Vector3(-8.70, 0, -0.6), Vector3(0.95, 0, -0.6), Vector3(7.1, 0, -0.6)]
const BUNKER_SIZE := Vector3(1.95, 0.62, 4.8)
const MUD_X := Vector2(2.0, 6.5)
const MUD_HALF_DEPTH := 3.5
const FIELD_EDGE := 10.0
const END_EDGE := 11.0

var equipment: Node3D


func _ready() -> void:
	var gravel := SurfaceTool.new()
	var mud := SurfaceTool.new()
	gravel.begin(Mesh.PRIMITIVE_TRIANGLES)
	mud.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x: int in range(-int(FIELD_EDGE * 2), int(FIELD_EDGE * 2)):
		for z: int in range(-int(END_EDGE * 2), int(END_EDGE * 2)):
			var a := _ground_point(x, z)
			var b := _ground_point(x + 1, z)
			var c := _ground_point(x, z + 1)
			var d := _ground_point(x + 1, z + 1)
			var wet := a.x >= MUD_X.x and a.x < MUD_X.y and a.z >= -MUD_HALF_DEPTH and a.z < MUD_HALF_DEPTH
			var tool := mud if wet else gravel
			for vertex: Vector3 in [a, b, c, b, d, c]:
				tool.add_vertex(vertex)
	var skin := ShaderMaterial.new()
	skin.shader = Ground
	skin.set_shader_parameter("mud_region", Vector3(MUD_X.x, MUD_X.y, MUD_HALF_DEPTH))
	_surface(gravel, &"gravel", skin, 0.63)
	_surface(mud, &"mud", skin, 0.36)
	_build_yard()


func _ground_point(column: int, row: int) -> Vector3:
	var x := column * 0.5
	var z := row * 0.5
	var crown := 1.0 - smoothstep(2.0, 4.6, absf(z))
	var west := 1.0 - smoothstep(2.6, 4.3, absf(x + 4.5))
	var east := 1.0 - smoothstep(1.6, 2.5, absf(x - 4.2))
	var rut := maxf(1.0 - absf(x - 3.5) * 2.0, 1.0 - absf(x - 5.0) * 2.0)
	var height := crown * (west * (0.25 + 0.035 * sin(z * 2.1 + x))
		+ east * (0.04 * sin(z * 1.4) - 0.12 * maxf(rut, 0.0)))
	return Vector3(x, height, z)


func _surface(tool: SurfaceTool, ground: StringName, skin: ShaderMaterial, friction: float) -> void:
	tool.generate_normals()
	var mesh := tool.commit()
	mesh.surface_set_material(0, skin)
	var body := StaticBody3D.new()
	body.name = String(ground).capitalize()
	body.collision_mask = 0
	body.set_meta("ground", ground)
	var material := PhysicsMaterial.new()
	material.friction = friction
	body.physics_material_override = material
	var art := MeshInstance3D.new()
	art.mesh = mesh
	art.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(art)
	var collider := CollisionShape3D.new()
	collider.shape = mesh.create_trimesh_shape()
	body.add_child(collider)
	add_child(body)


func _build_yard() -> void:
	equipment = Node3D.new()
	equipment.name = "YardStock"
	add_child(equipment)
	var builder := Warehouse.new()
	var art := Kit.Builder.new()
	for edge: float in [-FIELD_EDGE, FIELD_EDGE]:
		builder.solid(self, "SideFence", Vector3(edge, 0.74, 0), Vector3(0.15, 1.48, END_EDGE * 2))
		for z: float in range(-10, 11, 2):
			Pieces.fence(art, Vector3(edge, 0, z), PI * 0.5)
	for edge: float in [-END_EDGE, END_EDGE]:
		builder.solid(self, "EndFence", Vector3(0, 0.74, edge), Vector3(FIELD_EDGE * 2, 1.48, 0.15))
		for x: float in range(-9, 10, 2):
			Pieces.fence(art, Vector3(x, 0, edge))
	for at: Vector3 in BUNKERS:
		var base := at + Vector3.UP * (BUNKER_SIZE.y * 0.5)
		builder.solid(self, "TimberBunker", base, BUNKER_SIZE)
		art.box(base, BUNKER_SIZE, Color("676155"), 0.035)
		for z: float in [-1.52, 0.0, 1.52]:
			_stack(at + Vector3(0, 0.63, z))
	var green := Color("485350")
	var mill := SHED + Vector3.UP * 1.05
	builder.solid(self, "MillStore", mill, Vector3(5.6, 2.1, 2.25))
	art.box(mill, Vector3(5.6, 2.1, 2.25), green, 0.035)
	for x: int in 27:
		art.box(mill + Vector3(-2.6 + x * 0.20, 0.02, -1.132), Vector3(0.043, 2.03, 0.036), green.lightened(0.13))
	art.box(mill + Vector3(1.22, -0.19, -1.15), Vector3(1.32, 1.73, 0.065), Kit.MAST, 0.02)
	art.box(mill + Vector3(0, 1.09, 0), Vector3(5.9, 0.16, 2.64), Kit.STEEL, 0.035)
	_sign("WILLOW TIMBER", mill + Vector3(-0.6, 0.68, -1.17), 0.27, PI)
	_sign("GRAVEL HAUL ROAD", Vector3(-5.8, 0.96, -3.5), 0.19)
	_sign("MUD  ·  LOW SPEED", Vector3(6.1, 0.93, -3.45), 0.19)
	for z: float in [-4.0, 4.0]:
		for x: float in [2.65, 5.85]:
			art.box(Vector3(x, 0.31, z), Vector3(0.12, 0.62, 0.12), Kit.STEEL)
			art.box(Vector3(x, 0.55, z), Vector3(0.14, 0.14, 0.14), Kit.ENAMEL)
	for z: float in [-8.9, 7.7]:
		Props.pallet(equipment, Vector3(9.20, 0.004, z), PI * 0.5)
	Props.barrier(equipment, Vector3(-9.0, 0.004, -8.9))
	Props.pallet(equipment, Vector3(-9.25, 0.004, 7.7), PI * 0.5)
	art.build(self, "TimberYard")
	_build_surroundings()
	builder.free()


func _build_surroundings() -> void:
	var scenery := Kit.Builder.new()
	var turf := Color("777b56")
	scenery.box(Vector3(0, -0.25, 0), Vector3(56, 0.12, 57), turf)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1042
	for side: float in [-1.0, 1.0]:
		for i: int in 14:
			var at := Vector3(side * rng.randf_range(15.5, 26.0), 0, -24 + i * 3.55)
			_conifer(scenery, at, rng.randf_range(3.1, 6.2), i)
	for i: int in 13:
		var at := Vector3(-18 + i * 3.0, 0, rng.randf_range(-25.0, -15.0))
		_conifer(scenery, at, rng.randf_range(3.1, 5.6), i)
	scenery.build(self, "Surroundings", false)


func _conifer(art: Kit.Builder, at: Vector3, height: float, index: int) -> void:
	var foliage := Color("405341").lightened(float(index % 4) * 0.048)
	art.cylinder(at + Vector3.UP * height * 0.28, 0.12, height * 0.56, Color("665548"))
	var crown := CylinderMesh.new()
	crown.top_radius = 0.0
	crown.bottom_radius = height * 0.26
	crown.height = height * 0.58
	crown.radial_segments = 9
	for layer: int in 3:
		var scale_factor := 1.0 - layer * 0.24
		var pose := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_factor),
			at + Vector3.UP * height * (0.43 + layer * 0.19))
		art.add(crown, pose, foliage.lightened(layer * 0.05))


func _sign(text: String, at: Vector3, height: float, yaw := 0.0) -> void:
	var art := Kit.Builder.new()
	art.box(at, Vector3(2.5, height * 2.0, 0.06), Kit.INK, 0.02)
	if yaw == 0.0:
		art.box(Vector3(at.x, at.y * 0.5, at.z), Vector3(0.075, at.y, 0.075), Kit.STEEL)
	art.build(self, "YardSign")
	var sign := Kit.label(text, height, Kit.IVORY, false, false, false)
	sign.position = at + Basis(Vector3.UP, yaw) * Vector3.BACK * 0.034
	sign.rotation.y = yaw
	add_child(sign)


func _stack(at: Vector3) -> void:
	var stock := Props.body("TimberStack", at, 270.0, 0.57, true)
	Props.box(stock, Vector3(1.67, 0.43, 1.26), Vector3(0, 0.215, 0))
	var art := Kit.Builder.new()
	Timber.bundle(art, Vector3.ZERO, Vector2(1.67, 1.26), 0.43)
	art.build(stock, "StrappedTimber")
	Props.place(equipment, stock)


func wake_props_near(at: Vector3) -> void:
	Props.wake_near(equipment, at)
