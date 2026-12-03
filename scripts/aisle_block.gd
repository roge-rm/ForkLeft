extends RefCounted
## What closes an aisle in a Blocked aisle event: a broken-down Counterbalance or a spill, with
## barriers across the rest of the aisle. The collider across the whole aisle is the same for both.

const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const CounterArt := preload("res://art/kit/counterbalance_truck.gd")
const TINE_SIZE := Vector3(0.11, 0.045, 1.04)
const HEIGHT := 1.1
const BARRIER_WIDTH := 2.0


## A solid block across the aisle at event.at, event.size wide (x) and deep (z), with its art.
static func build(parent: Node3D, event: Dictionary) -> StaticBody3D:
	var size: Vector2 = event.size
	var block := StaticBody3D.new()
	block.name = "AisleBlock"
	block.collision_layer = 1
	block.collision_mask = 0
	block.position = event.at
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, HEIGHT, size.y)
	collider.shape = shape
	collider.position = Vector3.UP * HEIGHT * 0.5
	block.add_child(collider)
	var art := Kit.Builder.new()
	var left := -size.x * 0.5
	if event.kind == "truck":
		left = _truck_art(block, art, left)
	else:
		_spill_art(block, art, size)
	_barriers(art, left, size.x * 0.5)
	art.build(block, "Art")
	parent.add_child(block)
	return block


## A Counterbalance parked along the west end of the block with its forks down towards the
## wall, a hazard beacon on the guard and cones at its corners. Returns where it ends.
static func _truck_art(block: Node3D, art: Kit.Builder, left: float) -> float:
	var truck := Node3D.new()
	truck.name = "ParkedTruck"
	# Forks reach 2.06 m in front of the truck origin and the counterweight 1.0 m behind.
	truck.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(left + 2.1, 0.425, 0))
	block.add_child(truck)
	CounterArt.build(truck)
	CounterArt.paint(truck.get_node("Body"), Color("C8C2B0"), Color.TRANSPARENT)
	for wheel: Vector3 in [Vector3(-0.57, -0.13, -0.74), Vector3(0.57, -0.13, -0.74),
			Vector3(-0.57, -0.20, 0.74), Vector3(0.57, -0.20, 0.74)]:
		var hub := Node3D.new()
		hub.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), wheel)
		truck.add_child(hub)
		CounterArt.tire(hub, wheel.z < 0.0, signf(wheel.x))
	var mount := Node3D.new()
	mount.transform = Transform3D(Basis(Vector3.RIGHT, -0.0233), Vector3(0, -0.40, -1.02))
	truck.add_child(mount)
	var rails := Node3D.new()
	var inner := Node3D.new()
	var carriage := Node3D.new()
	mount.add_child(rails)
	rails.add_child(inner)
	mount.add_child(carriage)
	CounterArt.build_mast(rails, inner, carriage)
	for side: float in [-1.0, 1.0]:
		var tine := Node3D.new()
		tine.position = Vector3(side * 0.31, 0, -TINE_SIZE.z * 0.5)
		carriage.add_child(tine)
		CounterArt.fork(tine)
	# Amber beacon on the guard and an out-of-service tag on the mast.
	var at := Vector3(left + 2.1, 0, 0)
	art.cylinder(at + Vector3(0.3, 1.95, 0), 0.07, 0.05, Kit.MAST)
	art.cylinder(at + Vector3(0.3, 2.04, 0), 0.055, 0.13, Color("FFA41C"))
	for side: float in [-1.0, 1.0]:
		var tag := Kit.label("OUT OF\nSERVICE", 0.085, Color("C8372D"), false, true)
		tag.outline_modulate = Kit.IVORY
		tag.position = at + Vector3(0.55, 0.78, side * 0.535)
		tag.rotation.y = 0.0 if side > 0.0 else PI
		block.add_child(tag)
	for corner: Vector3 in [Vector3(left + 0.35, 0, 0.75), Vector3(left + 3.0, 0, 0.75),
			Vector3(left + 0.35, 0, -0.75), Vector3(left + 3.0, 0, -0.75)]:
		_cone(art, corner)
	return left + 3.15


## Orange traffic cone with a white band, base on y = 0.
static func _cone(art: Kit.Builder, base: Vector3) -> void:
	art.box(base + Vector3(0, 0.015, 0), Vector3(0.3, 0.03, 0.3), Kit.TIP, 0.0)
	var body := CylinderMesh.new()
	body.top_radius = 0.025
	body.bottom_radius = 0.12
	body.height = 0.5
	body.radial_segments = 12
	body.rings = 0
	art.add(body, Transform3D(Basis.IDENTITY, base + Vector3(0, 0.28, 0)), Kit.TIP)
	var band := CylinderMesh.new()
	band.top_radius = 0.058
	band.bottom_radius = 0.08
	band.height = 0.09
	band.radial_segments = 12
	band.rings = 0
	art.add(band, Transform3D(Basis.IDENTITY, base + Vector3(0, 0.33, 0)), Kit.IVORY)


## A glossy puddle across the aisle from a tipped drum, a few spilled cartons and a yellow
## wet-floor stand on each side.
static func _spill_art(block: Node3D, art: Kit.Builder, size: Vector2) -> void:
	# A lighter rim round a deeper middle reads as depth, with a few glints on top.
	var centres := [Vector3(0.1, 0, 0.1), Vector3(-1.2, 0, 0.75), Vector3(1.3, 0, -0.55)]
	var radii := [1.45, 0.75, 0.8]
	for layer: int in 2:
		var puddle := MeshInstance3D.new()
		puddle.name = "Puddle" if layer == 0 else "PuddleDeep"
		puddle.mesh = _puddle_mesh(centres, radii.map(func(r: float) -> float: return r * (1.0 - layer * 0.22)),
			Vector2(1.5, 0.95))
		puddle.position.y = 0.014 + layer * 0.004
		puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Coolant green and partly see-through, so the floor shows and it reads as liquid, not shadow.
		var wet := StandardMaterial3D.new()
		wet.albedo_color = Color("5E9E7C", 0.62) if layer == 0 else Color("34805E", 0.8)
		wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wet.roughness = 0.12
		wet.metallic_specular = 1.0
		wet.rim_enabled = true
		wet.rim = 0.3
		wet.rim_tint = 0.2
		wet.cull_mode = BaseMaterial3D.CULL_DISABLED
		puddle.material_override = wet
		block.add_child(puddle)
	for glint: Vector3 in [Vector3(-0.4, 0, 0.45), Vector3(0.75, 0, -0.2), Vector3(-1.35, 0, 0.9), Vector3(0.2, 0, -0.6)]:
		art.cylinder(glint + Vector3.UP * 0.024, 0.3, 0.002, Color("E9E4D6"), 0.0,
			Basis(Vector3.UP, 0.4) * Basis.from_scale(Vector3(1.0, 1.0, 0.2)), 12)
	# Drum on its side, its bung end at the puddle.
	var drum := Basis(Vector3.UP, 0.35) * Basis(Vector3.BACK, PI * 0.5)
	var drum_at := Vector3(-1.75, 0.29, 0.95)
	art.cylinder(drum_at, 0.29, 0.86, Color("2F5D8C"), 0.0, drum, 18)
	for rib: float in [-0.29, 0.0, 0.29]:
		art.cylinder(drum_at + drum * Vector3(0, rib, 0), 0.3, 0.03, Color("244A72"), 0.0, drum, 18)
	art.cylinder(drum_at + drum * Vector3(0, -0.43, 0), 0.27, 0.01, Kit.STEEL, 0.0, drum, 18)
	# Spilled cartons, one tipped and split.
	art.box(Vector3(0.9, 0.16, -0.85), Vector3(0.42, 0.32, 0.34), Kit.CARTON, Kit.LIGHT, Basis(Vector3.UP, 0.5))
	art.box(Vector3(1.35, 0.13, 0.85), Vector3(0.36, 0.26, 0.44), Kit.CARTON, Kit.LIGHT,
		Basis(Vector3.UP, -0.3) * Basis(Vector3.BACK, 0.18))
	art.box(Vector3(-0.35, 0.12, -0.8), Vector3(0.4, 0.24, 0.3), Kit.CARTON.darkened(0.12), Kit.LIGHT,
		Basis(Vector3.UP, 1.1))
	art.box(Vector3(-0.35, 0.245, -0.8), Vector3(0.4, 0.012, 0.3), Kit.TAPE, 0.0, Basis(Vector3.UP, 1.1))
	for stand: Vector3 in [Vector3(minf(size.x * 0.5 - 0.6, 1.9), 0, 1.35), Vector3(-minf(size.x * 0.5 - 0.6, 1.6), 0, -1.35)]:
		_wet_floor(block, art, stand, PI if stand.z < 0.0 else 0.0)


## A-frame wet-floor stand facing +z, or turned by `yaw`.
static func _wet_floor(block: Node3D, art: Kit.Builder, base: Vector3, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	for side: float in [-1.0, 1.0]:
		var lean := turn * Basis(Vector3.RIGHT, side * 0.2)
		art.box(base + turn * Vector3(0, 0.31, side * 0.065), Vector3(0.3, 0.62, 0.02), Kit.ENAMEL, 0.0, lean)
	art.box(base + Vector3(0, 0.625, 0), Vector3(0.2, 0.04, 0.05), Kit.ENAMEL, 0.0, turn)
	var sign := Kit.label("!", 0.16, Kit.INK_DEEP, false, true)
	sign.outline_modulate = Kit.INK_DEEP
	sign.position = base + turn * Vector3(0, 0.42, 0.142)
	sign.rotation = Vector3(-0.2, yaw, 0)
	block.add_child(sign)
	var words := Kit.label("CAUTION\nWET FLOOR", 0.034, Kit.INK_DEEP, false, true)
	words.position = base + turn * Vector3(0, 0.22, 0.106)
	words.rotation = Vector3(-0.2, yaw, 0)
	block.add_child(words)


## A flat puddle: one wavy blob per centre and radius, stretched by `stretch`, merged in one mesh.
static func _puddle_mesh(centres: Array, radii: Array, stretch: Vector2) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for index: int in centres.size():
		var centre: Vector3 = centres[index] + Vector3.UP * index * 0.0015
		var radius: float = radii[index]
		var steps := 28
		for step: int in steps:
			var points := []
			for k: int in [step, step + 1]:
				var angle := TAU * k / steps
				var wave := 1.0 + 0.16 * sin(angle * 3.0 + index * 1.7) + 0.08 * sin(angle * 5.0 + index)
				points.append(centre + Vector3(cos(angle) * stretch.x, 0, sin(angle) * stretch.y) * radius * wave
					/ maxf(stretch.x, stretch.y) * 1.4)
			tool.add_vertex(centre)
			tool.add_vertex(points[1])
			tool.add_vertex(points[0])
	return tool.commit()


## Barriers end to end from left to right, overlapping where they don't fit evenly.
static func _barriers(art: Kit.Builder, left: float, right: float) -> void:
	var width := right - left
	if width <= 0.2:
		return
	var count := ceili(width / BARRIER_WIDTH)
	var step := (width - BARRIER_WIDTH) / maxf(count - 1, 1)
	for index: int in count:
		var x := left + BARRIER_WIDTH * 0.5 + step * index if count > 1 else (left + right) * 0.5
		Pieces.barrier(art, Vector3(x, 0, 0))
