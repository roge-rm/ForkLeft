extends SceneTree

const Truck := preload("res://scripts/truck.gd")
const TruckScene := preload("res://scenes/truck.tscn")

class Controls extends Node3D:
	var steer := 0.0
	var drive := 0.0
	var brake_amount := 1.0
	var lift := 0.0
	var tilt := 0.0

var _fixture: Node3D
var _truck: Truck
var _controls: Controls
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var profiles := [Truck.COUNTERBALANCE, Truck.COMPACT, Truck.PNEUMATIC]
	if "--stand-up" in args:
		profiles = [Truck.STAND_UP]
	elif "--industrial" in args:
		profiles = [Truck.INDUSTRIAL, Truck.HANDLER]
	elif "--rough" in args:
		profiles = [Truck.ROUGH_HEAVY, Truck.ROUGH_NIMBLE]
	for profile: int in profiles:
		await _setup(profile)
		var body := _truck_body()
		await _check_locks(body, "flat")
		var rear: Node3D = _truck.get_node("Wheels/RearRight")
		if profile == Truck.COMPACT:
			var hub: Node3D = rear.get_child(0)
			_expect(hub.get_node("CompactTire").is_visible_in_tree() and not hub.get_child(0).is_visible_in_tree(),
				"A fresh Compact shows only its own tire art")
		var wheel_at := rear.global_position
		var rise := 0.13 if profile == Truck.HANDLER else 0.09
		_slab(Vector3(wheel_at.x, rise * 0.5, wheel_at.z), Vector3(0.44, rise, 0.44))
		await _steps(85)
		_expect(absf(_truck.rear_axle_roll) > 0.04, "Truck %d rear axle rocks up on its raised wheel" % profile)
		await _check_locks(body, "raised rear tire")

		await _setup(profile)
		var front: Node3D = _truck.get_node("Wheels/FrontLeft")
		wheel_at = front.global_position
		_slab(Vector3(wheel_at.x, 0.055, wheel_at.z), Vector3(0.44, 0.11, 0.44))
		await _steps(85)
		await _check_locks(_truck_body(), "raised front tire")

		await _setup(profile)
		front = _truck.get_node("Wheels/FrontLeft")
		wheel_at = front.global_position
		var top := Vector3(wheel_at.x, 0.082, wheel_at.z)
		var ramp_basis := Basis.from_euler(Vector3(0.29, 0.0, 0.23))
		var ramp := _slab(top - ramp_basis.y * 0.15, Vector3(0.62, 0.3, 0.62))
		ramp.basis = ramp_basis
		await _steps(85)
		_check_tread(front, top, ramp_basis.y)

		await _setup(profile, Vector3(0.16, 0.0, 0.12))
		_controls.steer = 1.0
		await _steps(35)
		var slope: Node3D = _fixture.get_node("Floor")
		for wheel: Node3D in _truck.wheels.get_children():
			_check_tread(wheel, slope.to_global(Vector3.UP * 0.15), slope.global_basis.y)
	if "--rough" not in args and "--stand-up" not in args and "--industrial" not in args:
		await _check_starter()
	_fixture.queue_free()
	await process_frame
	if _failures == 0:
		print("Wheel clearance passed: all trucks, full lock, articulated rear tire and sloping floor.")
	quit(mini(_failures, 1))


func _truck_body() -> MeshInstance3D:
	var art := "Body"
	match _truck.profile_index:
		Truck.COMPACT:
			art = "CompactElectric/Body"
		Truck.PNEUMATIC:
			art = "PneumaticDiesel/Body"
		Truck.ROUGH_HEAVY:
			art = "RoughHeavy/Body"
		Truck.ROUGH_NIMBLE:
			art = "RoughNimble/Body"
		Truck.STAND_UP:
			art = "StandUp/Body"
		Truck.INDUSTRIAL:
			art = "IndustrialHeavy/Body"
		Truck.HANDLER:
			art = "ContainerHandler/Body"
	return _truck.get_node("TruckArt/%s/Body" % art)


func _check_starter() -> void:
	await _setup(Truck.STARTER)
	var body: MeshInstance3D = _truck.get_node("TruckArt/MiniElectric/Body/Body")
	var rear: Node3D = _truck.get_node("Wheels/RearLeft")
	var spare: Node3D = _truck.get_node("Wheels/RearRight")
	_expect(rear.position.x == 0.0 and not spare.visible and _truck.grounded,
		"Starter rests on two front tires and one centred rear tire")
	for steer: float in [0.0, -0.5, 0.5, -1.0, 1.0]:
		_controls.steer = steer
		await _steps(18)
		await process_frame
		for wheel: Node3D in [_truck.wheels.get_node("FrontLeft"), _truck.wheels.get_node("FrontRight"), rear]:
			var tire: Node3D = wheel.get_child(0)
			var radius := Truck.STARTER_REAR_RADIUS if wheel == rear else Truck.STARTER_FRONT_RADIUS
			var width := Truck.STARTER_REAR_WIDTH if wheel == rear else Truck.STARTER_FRONT_WIDTH
			_expect(not _cuts_tire(body.mesh.get_faces(), tire.global_transform.affine_inverse() * body.global_transform,
				radius, width), "Starter's %s clears the chassis at steer %.1f" % [wheel.name, steer])
		var mount: MeshInstance3D = _truck.get_node("TruckArt/MiniElectric/SteeringMount")
		_expect(_distance_to_link_end(mount, rear.get_child(0).global_position) < 0.02,
			"The centred steering mount stays attached")
	_truck.apply_profile(Truck.COMPACT)
	_expect(spare.visible and rear.position.x < 0.0 and not body.is_visible_in_tree(),
		"Switching trucks restores the four-wheel body and axle")
	_expect(_truck_body().is_visible_in_tree() and rear.get_node("Tire/CompactTire").is_visible_in_tree(),
		"Switching to the Compact enables its body and tire art")
	_expect(_truck.mast._compact_guard.is_visible_in_tree() and _truck.mast._compact_forks[0].is_visible_in_tree(),
		"Compact mast uses its load guard and orange forks")
	_truck.apply_profile(0)
	_expect(not _truck.mast._compact_guard.is_visible_in_tree() and not _truck.mast._compact_forks[0].is_visible_in_tree(),
		"Switching away from the Compact restores the standard mast")
	_expect(_truck_body().is_visible_in_tree() and not rear.get_node("Tire/CompactTire").is_visible_in_tree(),
		"Switching to Counterbalance hides the Compact art")


func _check_locks(body: MeshInstance3D, label: String) -> void:
	var faces := body.mesh.get_faces()
	for steer: float in [0.0, -0.5, 0.5, -1.0, 1.0]:
		_controls.steer = steer
		await _steps(18)
		await process_frame
		for wheel: Node3D in _truck.wheels.get_children():
			var rear := wheel.position.z > 0.0
			var radius := _truck._wheel_radius(rear)
			var width := _truck.wheel_width(rear, wheel)
			var tire: Node3D = wheel.get_child(0)
			_expect(not _cuts_tire(faces, tire.global_transform.affine_inverse() * body.global_transform, radius, width),
				"Truck %d %s clears the body at steer %.1f on %s" % [_truck.profile_index, wheel.name, steer, label])
			_check_axle(tire, rear, radius, width)


func _check_axle(tire: Node3D, rear: bool, radius: float, width: float) -> void:
	var axle: Node3D = _truck.get_node("TruckArt/RearAxle" if rear else "TruckArt/FrontAxle")
	var beam: MeshInstance3D = axle.get_node("Beam")
	var mount: MeshInstance3D = axle.get_node("Mount")
	var wheel: Node3D = tire.get_parent()
	var link: MeshInstance3D = axle.get_node("LeftLink" if wheel.position.x < 0 else "RightLink")
	var joint: Node3D = tire.get_node("Spindle/AxleJoint")
	_expect(_distance_to_link_end(link, joint.global_position) < 0.02,
		"Outer link stays attached to the visible wheel hub")
	_expect(_distance_to_link_end(beam, link.to_global(Vector3.DOWN * 0.5)) < 0.025,
		"Outer link stays attached to the centre beam")
	_expect(_distance_to_link_end(mount, beam.global_position) < 0.02, "Axle beam stays attached to its chassis mount")
	for piece: MeshInstance3D in [link, beam]:
		_expect(not _cuts_tire(piece.mesh.get_faces(), tire.global_transform.affine_inverse() * piece.global_transform,
			radius, width), "%s %s clears the tire tread" % [wheel.name, piece.name])


func _distance_to_link_end(link: MeshInstance3D, at: Vector3) -> float:
	return minf(link.to_global(Vector3.UP * 0.5).distance_to(at),
		link.to_global(Vector3.DOWN * 0.5).distance_to(at))


func _cuts_tire(faces: PackedVector3Array, transform: Transform3D, radius: float, width: float) -> bool:
	var inside_radius := radius - 0.005
	for i in range(0, faces.size(), 3):
		var a := transform * faces[i]
		var b := transform * faces[i + 1]
		var c := transform * faces[i + 2]
		if minf(a.x, minf(b.x, c.x)) > radius or maxf(a.x, maxf(b.x, c.x)) < -radius:
			continue
		if minf(a.z, minf(b.z, c.z)) > radius or maxf(a.z, maxf(b.z, c.z)) < -radius:
			continue
		for section: float in [-0.4 * width, 0.0, 0.4 * width]:
			var points := PackedVector3Array()
			_slice_edge(a, b, section, points)
			_slice_edge(b, c, section, points)
			_slice_edge(c, a, section, points)
			if points.size() >= 2:
				var centre := Vector3(0, section, 0)
				var near := Geometry3D.get_closest_point_to_segment(centre, points[0], points[1])
				if centre.distance_squared_to(near) < inside_radius * inside_radius:
					return true
	return false


func _slice_edge(a: Vector3, b: Vector3, level: float, points: PackedVector3Array) -> void:
	if (a.y <= level and b.y > level) or (b.y <= level and a.y > level):
		points.append(a.lerp(b, inverse_lerp(a.y, b.y, level)))


func _check_tread(wheel: Node3D, at: Vector3, normal: Vector3) -> void:
	var tire: Node3D = wheel.get_child(0)
	var art: Node3D = tire.get_child(0)
	match _truck.profile_index:
		Truck.COMPACT:
			art = tire.get_node("CompactTire")
		Truck.PNEUMATIC:
			art = tire.get_node("PneumaticTire")
		Truck.ROUGH_HEAVY:
			art = tire.get_node("RoughHeavyTire")
		Truck.ROUGH_NIMBLE:
			art = tire.get_node("RoughNimbleTire")
		Truck.STAND_UP:
			art = tire.get_node("StandUpTire")
		Truck.INDUSTRIAL:
			art = tire.get_node("IndustrialTire")
		Truck.HANDLER:
			art = tire.get_node("HandlerTire")
	var tread: MeshInstance3D = art.get_child(0)
	var faces := tread.mesh.get_faces()
	var depth := INF
	for point: Vector3 in faces:
		depth = minf(depth, (tread.to_global(point) - at).dot(normal))
	_expect(absf(depth) < 0.006,
		"Truck %d %s keeps the tread at the ramp surface (%.3f m)" % [_truck.profile_index, wheel.name, depth])


func _setup(profile: int, slope := Vector3.ZERO) -> void:
	if is_instance_valid(_fixture):
		_fixture.queue_free()
		await process_frame
	_fixture = Node3D.new()
	var floor := _slab(Vector3(0, -0.15, 5), Vector3(32, 0.3, 32))
	floor.name = "Floor"
	floor.rotation = slope
	_controls = Controls.new()
	_controls.name = "DriveInput"
	_fixture.add_child(_controls)
	_truck = TruckScene.instantiate()
	if slope != Vector3.ZERO:
		_truck.basis = floor.basis
		_controls.lift = 1.0
	_fixture.add_child(_truck)
	root.add_child(_fixture)
	_truck.apply_profile(profile)
	if profile >= Truck.INDUSTRIAL:
		_truck.position.y = Truck.PROFILES[profile].ride_height
	await _steps(90)
	_controls.lift = 0.0


func _slab(at: Vector3, size: Vector3) -> StaticBody3D:
	var floor := StaticBody3D.new()
	floor.position = at
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	floor.add_child(collider)
	_fixture.add_child(floor)
	return floor


func _steps(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
