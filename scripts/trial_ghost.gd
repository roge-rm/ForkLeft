extends Node3D
## Replays a saved best Time trial run as a translucent truck and pallet.
## Visual only: no collision, physics, shadows or sound.

const Mast := preload("res://scripts/mast.gd")
const INTERVAL := 0.1
const VERSION := 1
const MAGIC := 0x47464c46
## Time, truck position and rotation, lift, tilt, side shift, half spacing, pallet position and rotation.
const STRIDE := 19
const CAB_HIDE_DISTANCE := 2.0
const COLOUR := Color(0.58, 0.80, 1.0, 0.38)
# Mast stage travel, matching mast._update_shapes for trucks without a reach or heavy kit.
const INNER_START := 0.75
const INNER_TRAVEL := 1.6
const BACKREST := Vector3(0, 0.13, 0.005)

static var _material: StandardMaterial3D

var samples := PackedFloat32Array()
var _truck: Node3D
var _pallet: Node3D
var _rails: Node3D
var _inner: Node3D
var _carriage: Node3D
var _chains: Array[Node3D] = []
var _chain_spots: Array[Vector3] = []
var _tines: Array[Node3D] = []
var _backrest: Node3D
var _mount := Transform3D.IDENTITY
var _tine_length := 1.04
var _cursor := 0


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.albedo_color = COLOUR
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_material.disable_receive_shadows = true
		_material.disable_fog = true
		_material.emission_enabled = true
		_material.emission = Color(0.16, 0.24, 0.34)
	return _material


static func capture(time: float, truck: Node3D, mast: Node3D, pallet: Node3D) -> PackedFloat32Array:
	var quat := truck.global_basis.get_rotation_quaternion()
	var load_quat := pallet.global_basis.get_rotation_quaternion()
	var at := truck.global_position
	var load_at := pallet.global_position
	return PackedFloat32Array([time, at.x, at.y, at.z, quat.x, quat.y, quat.z, quat.w,
		mast.height, mast.tilt, mast.side_shift, mast.half_spacing,
		load_at.x, load_at.y, load_at.z, load_quat.x, load_quat.y, load_quat.z, load_quat.w])


static func save_run(path: String, run: PackedFloat32Array) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return FileAccess.get_open_error()
	file.store_32(MAGIC)
	file.store_16(VERSION)
	file.store_16(STRIDE)
	file.store_32(run.size() / STRIDE)
	file.store_buffer(run.to_byte_array())
	file.close()
	return OK


static func load_run(path: String) -> PackedFloat32Array:
	if not FileAccess.file_exists(path):
		return PackedFloat32Array()
	var file := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null or file.get_32() != MAGIC or file.get_16() != VERSION or file.get_16() != STRIDE:
		return PackedFloat32Array()
	var count := file.get_32()
	var run := file.get_buffer(count * STRIDE * 4).to_float32_array()
	return run if run.size() == count * STRIDE else PackedFloat32Array()


func _init() -> void:
	name = "TrialGhost"
	top_level = true
	visible = false


## Copies the meshes the player's truck and pallet show right now.
func build(truck: Node3D, mast: Node3D, pallet: Node3D) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_chains.clear()
	_chain_spots.clear()
	_tines.clear()
	_truck = _holder(self, "Truck")
	_pallet = _holder(self, "Pallet")
	_mount = mast.transform
	_tine_length = mast._tine_size.z
	var moving: Array[Node] = [mast, mast._backrest]
	moving.append_array(mast._tines)
	var operator := truck.get_node_or_null("TruckArt/Operator")
	if operator != null:
		moving.append(operator)
	_copy(truck, truck, _truck, moving)
	_rails = _part(mast._rails, [mast._inner_rails])
	_inner = _part(mast._inner_rails, mast._chains)
	for chain: Node3D in mast._chains:
		_chains.append(_part(chain, []))
		_chain_spots.append(chain.position)
	_carriage = _part(mast._carriage, [])
	for tine: Node3D in mast._tines:
		_tines.append(_part(tine, []))
	_backrest = _part(mast._backrest, [])
	_copy(pallet, pallet, _pallet, [])
	_cursor = 0


func has_run() -> bool:
	return samples.size() >= STRIDE * 2


func duration() -> float:
	return samples[samples.size() - STRIDE] if has_run() else 0.0


## Truck transform, pallet transform and mast values at `time`, blended between samples.
func pose_at(time: float) -> Dictionary:
	var count := samples.size() / STRIDE
	time = clampf(time, samples[0], duration())
	if _cursor >= count - 1 or samples[_cursor * STRIDE] > time:
		_cursor = 0
	while _cursor < count - 2 and samples[(_cursor + 1) * STRIDE] <= time:
		_cursor += 1
	var a := _cursor * STRIDE
	var b := a + STRIDE
	var span := samples[b] - samples[a]
	var weight := clampf((time - samples[a]) / span, 0.0, 1.0) if span > 0.0 else 1.0
	var mast: Array[float] = []
	for index: int in 4:
		mast.append(lerpf(samples[a + 8 + index], samples[b + 8 + index], weight))
	return {
		"truck": _transform_at(a + 1, b + 1, weight), "pallet": _transform_at(a + 12, b + 12, weight),
		"height": mast[0], "tilt": mast[1], "shift": mast[2], "spacing": mast[3],
	}


func show_at(time: float) -> void:
	if not has_run() or _truck == null:
		return
	var pose := pose_at(time)
	_truck.transform = pose.truck
	_pallet.transform = pose.pallet
	pose_mast(pose.height, pose.tilt, pose.shift, pose.spacing)


## Puts the mast stages, chains, tines and backrest where the real mast would.
func pose_mast(height: float, tilt: float, shift: float, spacing: float) -> void:
	var tilted := Basis(Vector3.RIGHT, tilt)
	_rails.transform = _mount * Transform3D(tilted, Vector3.ZERO)
	var rise := clampf(height - INNER_START, 0.0, INNER_TRAVEL)
	_inner.transform = _rails.transform.translated_local(Vector3.UP * rise)
	var chain_length := maxf(rise + Mast.CHAIN_TOP - height - Mast.CHAIN_ANCHOR, 0.05)
	for index: int in _chains.size():
		_chains[index].transform = _inner.transform * Transform3D(
			Basis.from_scale(Vector3(1, chain_length, 1)), _chain_spots[index])
	_carriage.transform = _mount * Transform3D(tilted, tilted * Vector3.UP * height)
	for index: int in _tines.size():
		var x := shift + (-spacing if index == 0 else spacing)
		_tines[index].transform = _carriage.transform.translated_local(Vector3(x, 0, -_tine_length * 0.5))
	_backrest.transform = _carriage.transform.translated_local(BACKREST + Vector3(shift, 0, 0))


## Hides the ghost in cab view while it is close enough to fill the screen.
func update_visibility(allowed: bool, camera: Camera3D, in_cab: bool) -> void:
	var near := in_cab and camera != null and _truck != null \
		and camera.global_position.distance_to(_truck.global_position) < CAB_HIDE_DISTANCE
	visible = allowed and has_run() and _truck != null and not near


func truck_pivot() -> Node3D:
	return _truck


func mast_pivots() -> Array[Node3D]:
	var pivots: Array[Node3D] = [_rails, _inner, _carriage]
	pivots.append_array(_chains)
	pivots.append_array(_tines)
	pivots.append(_backrest)
	return pivots


func _transform_at(a: int, b: int, weight: float) -> Transform3D:
	var from := Quaternion(samples[a + 3], samples[a + 4], samples[a + 5], samples[a + 6]).normalized()
	var to := Quaternion(samples[b + 3], samples[b + 4], samples[b + 5], samples[b + 6]).normalized()
	var start := Vector3(samples[a], samples[a + 1], samples[a + 2])
	var end := Vector3(samples[b], samples[b + 1], samples[b + 2])
	return Transform3D(Basis(from.slerp(to, weight)), start.lerp(end, weight))


func _holder(parent: Node3D, label: String) -> Node3D:
	var node := Node3D.new()
	node.name = label
	parent.add_child(node)
	return node


## A ghost pivot holding the meshes under `source`, apart from those under `skip`.
func _part(source: Node3D, skip: Array) -> Node3D:
	var pivot := _holder(_truck, source.name)
	_copy(source, source, pivot, skip)
	return pivot


func _copy(node: Node, frame: Node3D, target: Node3D, skip: Array) -> void:
	for child: Node in node.get_children():
		if child in skip:
			continue
		if child is Node3D and not child.visible:
			continue
		if child is MeshInstance3D and child.mesh != null:
			var copy := MeshInstance3D.new()
			copy.mesh = child.mesh
			copy.transform = frame.global_transform.affine_inverse() * child.global_transform
			copy.material_override = material()
			copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			copy.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			target.add_child(copy)
		_copy(child, frame, target, skip)
