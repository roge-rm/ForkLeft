extends RefCounted
## What closes an aisle in a Blocked aisle event: a parked truck or a spill, with barriers across
## the rest of the aisle. The art here is a placeholder. Swap _truck_art and _spill_art for the
## finished props; the collider across the whole aisle stays as it is.

const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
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
		left = _truck_art(art, left)
	else:
		_spill_art(art, size)
	_barriers(art, left, size.x * 0.5)
	art.build(block, "Art")
	parent.add_child(block)
	return block


## A forklift parked across the west end of the block, forks lowered. Returns where it ends.
static func _truck_art(art: Kit.Builder, left: float) -> float:
	var centre := left + 1.25
	art.box(Vector3(centre, 0.55, 0), Vector3(1.9, 0.75, 1.1), Kit.ENAMEL, Kit.HEAVY)
	art.box(Vector3(centre - 0.75, 0.75, 0), Vector3(0.45, 0.6, 1.0), Kit.MAST, Kit.MEDIUM)
	art.box(Vector3(centre + 0.1, 1.05, 0), Vector3(0.5, 0.3, 0.6), Kit.SEAT, Kit.MEDIUM)
	for x: float in [centre - 0.5, centre + 0.7]:
		for z: float in [-0.5, 0.5]:
			art.box(Vector3(x, 1.55, z), Vector3(0.06, 1.3, 0.06), Kit.INK, 0.0)
	art.box(Vector3(centre + 0.1, 2.2, 0), Vector3(1.35, 0.06, 1.06), Kit.INK, Kit.LIGHT)
	art.box(Vector3(centre + 1.0, 1.25, 0), Vector3(0.12, 2.3, 0.9), Kit.MAST, Kit.LIGHT)
	for z: float in [-0.25, 0.25]:
		art.box(Vector3(centre + 1.55, 0.04, z), Vector3(1.0, 0.05, 0.1), Kit.MAST)
	for x: float in [centre - 0.6, centre + 0.6]:
		for z: float in [-0.56, 0.56]:
			art.cylinder(Vector3(x, 0.23, z), 0.23, 0.18, Kit.TIRE, 0.0, Basis(Vector3.RIGHT, PI * 0.5))
	return left + 2.6


## A dark spill pooled across the aisle, with a yellow wet-floor stand.
static func _spill_art(art: Kit.Builder, size: Vector2) -> void:
	var stain := Color("4a4038")
	for blot: Vector3 in [Vector3(-0.3, 0, 0.9), Vector3(0.6, 0, -0.8), Vector3(-1.1, 0, -0.5),
			Vector3(1.4, 0, 0.6), Vector3(0.1, 0, 0)]:
		var radius := 0.9 if blot == Vector3(0.1, 0, 0) else 0.55
		art.cylinder(Vector3(blot.x, 0.006, blot.z), radius, 0.004, stain, 0.0, Basis.IDENTITY, 20)
	var stand := Vector3(minf(size.x * 0.5 - 0.6, 1.6), 0, 1.3)
	for side: float in [-1.0, 1.0]:
		art.box(stand + Vector3(0, 0.33, side * 0.12), Vector3(0.32, 0.66, 0.025), Kit.ENAMEL, 0.0,
			Basis(Vector3.RIGHT, side * 0.18))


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
