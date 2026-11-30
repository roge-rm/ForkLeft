extends Node3D

const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const Props := preload("res://scripts/scenery_props.gd")
const RackFrame := preload("res://scripts/rack_frame.gd")
const Shell := preload("res://art/kit/receiving_shell.gd")
const PAINT := Kit.IVORY

@onready var racks: Node3D = $Racks
var _switchback_racks: Node3D
var _receiving_ramp: StaticBody3D
var _dock_equipment: Node3D


func _ready() -> void:
	solid(self, "Floor", Vector3(0, -0.15, 0), Vector3(20, 0.3, 22))
	var floor_art := MeshInstance3D.new()
	floor_art.name = "FloorArt"
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(20, 0.3, 22)
	floor_mesh.material = Kit.floor_material()
	floor_art.mesh = floor_mesh
	floor_art.position = Vector3(0, -0.15, 0)
	floor_art.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_art)

	Shell.build(self)
	_dock_equipment = Node3D.new()
	_dock_equipment.name = "DockEquipment"
	add_child(_dock_equipment)
	Shell.stock_dock(_dock_equipment)

	_rack_row("WestRack", Vector3(-3.2, 0, -3.5), Vector3(2.1, 2.2, 6), 1.0, 3, [1.05, 2.1], "C", 1)
	_rack_row("EastRack", Vector3(3.2, 0, -3.5), Vector3(2.1, 2.2, 6), -1.0, 3, [1.05, 2.1], "C", 4)
	_rack_row("YardIsland", Vector3(3.2, 0, 4.8), Vector3(2.1, 1.3, 3), -1.0, 2, [1.2])

	# Ivory floor plan: aisle edges, dock lane and a dashed cross aisle.
	var paint := Kit.Builder.new()
	for x: float in [-2.0, 2.0]:
		paint.box(Vector3(x, 0.005, -3.5), Vector3(0.08, 0.01, 7.2), PAINT)
	for x: float in [-1.55, 1.55]:
		paint.box(Vector3(x, 0.005, -8.4), Vector3(0.08, 0.01, 3), PAINT)
	paint.box(Vector3(0, 0.005, -9.85), Vector3(3.2, 0.01, 0.08), PAINT)
	for x: float in [-7, -5, -3, -1, 1, 3, 5, 7]:
		paint.box(Vector3(x, 0.006, 2), Vector3(1.05, 0.01, 0.08), PAINT)
	paint.build(self, "FloorPaint", false, true)
	# Aisle letter stencilled at the aisle mouth, read when driving towards -Z.
	var aisle := Kit.label("C", 1.1, Kit.IVORY, true, true)
	aisle.name = "AisleStencil"
	aisle.position = Vector3(-1.05, 0.012, -0.2)
	add_child(aisle)


func reset_props(active: bool, switchback := false) -> void:
	if switchback and _switchback_racks == null:
		_switchback_racks = Node3D.new()
		_switchback_racks.name = "SwitchbackRacks"
		add_child(_switchback_racks)
		_add_switchback_racks()
	elif not switchback and _switchback_racks != null:
		# Clear pending impacts before taking the racks and debris out of the world.
		Props.reset(_switchback_racks, false)
		remove_child(_switchback_racks)
		_switchback_racks.queue_free()
		_switchback_racks = null
	Props.reset(_dock_equipment, active)
	Props.reset(racks, active)
	if _switchback_racks != null:
		Props.reset(_switchback_racks, active)


func set_receiving_ramp(active: bool) -> void:
	$AisleStencil.visible = not active
	if active and _receiving_ramp == null:
		_receiving_ramp = _build_receiving_ramp()
		add_child(_receiving_ramp)
	elif not active and _receiving_ramp != null:
		remove_child(_receiving_ramp)
		_receiving_ramp.queue_free()
		_receiving_ramp = null


func _build_receiving_ramp() -> StaticBody3D:
	var ramp := StaticBody3D.new()
	ramp.name = "ReceivingRamp"
	ramp.position = Vector3(2.85, 0, -8.60)
	ramp.rotation.y = PI * 0.5
	const HALF_WIDTH := 1.4
	var profile: Array[Vector2] = [Vector2(-3.1, 0), Vector2(-0.8, 0.56),
		Vector2(0.8, 0.56), Vector2(3.1, 0)]
	var points := PackedVector3Array()
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_material(Kit.material(Kit.YARD_CONCRETE))
	var paint := Kit.Builder.new()
	for section: Vector2 in profile:
		for side: float in [-1.0, 1.0]:
			points.append(Vector3(side * HALF_WIDTH, section.y, section.x))
	# Bury the underside so the ramp meets the slab without a step at either end.
	for end: float in [profile.front().x, profile.back().x]:
		for side: float in [-1.0, 1.0]:
			points.append(Vector3(side * HALF_WIDTH, -0.08, end))
	for i: int in range(profile.size() - 1):
		var a := points[2 * i]
		var b := points[2 * i + 1]
		var c := points[2 * i + 3]
		var d := points[2 * i + 2]
		var along := d - a
		var normal := along.cross(Vector3.RIGHT).normalized()
		Kit._quad(mesh, [a, b, c, d], normal)
		for side: float in [-1.0, 1.0]:
			var edge_from := a if side < 0.0 else b
			var edge_to := d if side < 0.0 else c
			Kit._quad(mesh, [edge_from, edge_to, Vector3(edge_to.x, -0.08, edge_to.z),
				Vector3(edge_from.x, -0.08, edge_from.z)], Vector3.RIGHT * side)
			var basis := Basis(Vector3.RIGHT, -atan2(along.y, along.z))
			var edge := (edge_from + edge_to) * 0.5 + normal * 0.009 - Vector3.RIGHT * side * 0.10
			paint.box(edge, Vector3(0.09, 0.006, along.length()), Kit.ENAMEL, 0.0, basis)
	var collision := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	collision.shape = hull
	ramp.add_child(collision)
	var art := MeshInstance3D.new()
	art.mesh = mesh.commit()
	ramp.add_child(art)
	paint.build(ramp, "EdgePaint", false, true)
	return ramp


func wake_props_near(at: Vector3) -> void:
	Props.wake_near(_dock_equipment, at)
	Props.wake_near(racks, at)
	if _switchback_racks != null:
		Props.wake_near(_switchback_racks, at)


func sound_props() -> Array[Node]:
	var scenery := racks.get_children()
	scenery.append_array(_dock_equipment.get_children())
	if _switchback_racks != null:
		scenery.append_array(_switchback_racks.get_children())
	return scenery


func _add_switchback_racks() -> void:
	# Continue the east row to both walls, with one cross aisle between the rows.
	_rack_row("NorthExtension", Vector3(3.2, 0, -8.66), Vector3(2.1, 2.2, 4.32),
		-1.0, 2, [1.05, 2.1], "", 1, _switchback_racks)
	_rack_row("SouthExtension", Vector3(3.2, 0, 8.56), Vector3(2.1, 2.2, 4.52),
		-1.0, 2, [1.05, 2.1], "", 1, _switchback_racks)


func _rack_row(label: String, centre: Vector3, size: Vector3, aisle: float, bays: int,
		levels: Array[float], letter := "", first_bay := 1, parent: Node3D = null) -> void:
	if parent == null:
		parent = racks
	var pitch := size.z / bays
	var segment := Vector3(size.x, size.y, pitch - 0.07)
	var foot_height := size.y * 0.43
	for slot: int in bays:
		var at := centre + Vector3(0, 0, -size.z * 0.5 + pitch * (slot + 0.5))
		var rack := Props.rack(label + str(slot + 1), at)
		_rack_shapes(rack, segment, levels, foot_height)
		var art_at := Vector3.UP * segment.y * 0.5
		Pieces.rack_block(rack, "RackArt", art_at, segment, aisle, 1, levels, letter,
			first_bay + slot, slot == bays - 1, foot_height)
		Props.place(parent, rack)
		for side: float in [-1.0, 1.0]:
			var stock := at + Vector3(side * 0.51, 0.002, 0)
			Props.stocked_pallet(parent, stock, PI * 0.5, false)
			for level: float in levels:
				if level < levels.back():
					Props.stocked_pallet(parent, stock + Vector3.UP * (level + 0.045), PI * 0.5, true)


func _rack_shapes(rack: RackFrame, size: Vector3, levels: Array[float], foot_height: float) -> void:
	var post := 0.09
	var post_x := (size.x - post) * 0.5
	var post_z := (size.z - post) * 0.5
	for x: float in [-post_x, -0.10, 0.10, post_x]:
		for z: float in [-post_z, post_z]:
			Props.box(rack, Vector3(post, size.y - foot_height, post), Vector3(x, (size.y + foot_height) * 0.5, z))
			var foot := Props.box(rack, Vector3(post, foot_height, post), Vector3(x, foot_height * 0.5, z))
			var art := Kit.Builder.new()
			art.box(Vector3.ZERO, Vector3(post, foot_height, post), Kit.INK, Kit.LIGHT)
			art.box(Vector3.DOWN * (foot_height * 0.5 - 0.01), Vector3(post + 0.05, 0.02, post + 0.05), Kit.INK_DEEP)
			art.build(foot, "Support")
			rack.supports.append(foot)
	for level: float in levels:
		if level < levels.back():
			Props.box(rack, Vector3(size.x - post, 0.08, size.z - post), Vector3(0, level + 0.005, 0))
		else:
			for side: float in [-1.0, 1.0]:
				Props.box(rack, Vector3(0.06, 0.13, size.z - post), Vector3(side * post_x, level - 0.02, 0))


## Static box with collision only, on layer 1.
func solid(parent: Node3D, label: String, centre: Vector3, dimensions: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collision.shape = shape
	body.add_child(collision)
	body.position = centre
	parent.add_child(body)
	return body


## Box drawn with the kit's soft material. Solid boxes also get collision and a bevel.
func box(parent: Node3D, label: String, centre: Vector3, dimensions: Vector3, colour: Color, solid_box: bool = true) -> Node3D:
	var item: Node3D = solid(parent, label, centre, dimensions) if solid_box else Node3D.new()
	if not solid_box:
		item.name = label
		item.position = centre
		parent.add_child(item)
	var art := Kit.Builder.new()
	art.box(Vector3.ZERO, dimensions, colour, Kit.LIGHT if solid_box else 0.0)
	art.build(item, "Art", solid_box)
	return item
