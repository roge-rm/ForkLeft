extends SubViewportContainer

signal picked(what: String)

const Truck := preload("res://scripts/truck.gd")
const TruckScene := preload("res://scenes/truck.tscn")
const Campaign := preload("res://scripts/campaign.gd")
const FleetTrim := preload("res://scripts/fleet_trim.gd")
const CameraRig := preload("res://scripts/camera_rig.gd")
const Kit := preload("res://art/kit/service_kit.gd")

var rotate_preview := true
var _profile := -1
var _viewport: SubViewport
var _camera: Camera3D
var _scene: Node3D
var _pivot: Node3D
var _truck: Truck
var _kit: Dictionary
var _cab := false
var _showroom_pose: Transform3D
var _look := Vector2.ZERO
var _dragging := false
var _parked := 0
var _width := 15.0
var _height := 10.0


func setup(career: RefCounted, profile: int = -1) -> void:
	if is_instance_valid(_viewport):
		remove_child(_viewport)
		_viewport.queue_free()
	_profile = profile
	_cab = false
	_dragging = false
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.gui_disable_input = true
	add_child(_viewport)
	_scene = Node3D.new()
	_viewport.add_child(_scene)
	_camera = Camera3D.new()
	_scene.add_child(_camera)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.environment = Environment.new()
	_camera.environment.background_mode = Environment.BG_COLOR
	_camera.environment.background_color = Color("b5d2e4")
	_camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_camera.environment.ambient_light_color = Color("e1edff")
	_camera.environment.ambient_light_energy = 0.46
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -32, 0)
	sun.light_energy = 0.51
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 36.0
	sun.light_color = Color("fff0d7")
	_scene.add_child(sun)
	if profile < 0:
		_yard(career, sun)
	else:
		_showroom(career, profile)
	if not resized.is_connected(_fit):
		resized.connect(_fit)
	_fit()
	set_process(profile >= 0)


func _fit() -> void:
	_camera.size = maxf(_height, _width * size.y / maxf(size.x, 1.0))


func _process(delta: float) -> void:
	if not _cab and rotate_preview and not _dragging and is_visible_in_tree():
		_pivot.rotate_y(delta * 0.28)


func set_paint(index: int) -> void:
	var kit := _kit.duplicate()
	kit.paint = index
	FleetTrim.apply(_truck, _truck.profile_index, kit)


func set_cab(enabled: bool) -> void:
	if _profile < 0:
		return
	_cab = enabled
	_dragging = false
	_look = Vector2.ZERO
	if enabled:
		_camera.set_perspective(72.0, 0.03, 90.0)
		_cab_pose()
	else:
		_camera.global_transform = _showroom_pose
		_camera.set_orthogonal(_camera.size, 0.05, 100.0)
		_fit()


func _cab_pose() -> void:
	var eye := CameraRig.CAB_OFFSET
	eye += Truck.PROFILES[_profile].get("cab_offset", Vector3.ZERO)
	if _profile == Truck.REACH:
		eye = CameraRig.REACH_CAB_OFFSET
	elif _profile == Truck.STAND_UP:
		eye = CameraRig.StandUpArt.EYE
	var basis := Basis(Vector3.UP, _look.x) * Basis(Vector3.RIGHT, CameraRig.CAB_PITCH + _look.y)
	_camera.global_transform = _truck.global_transform * Transform3D(basis, eye)


func _gui_input(event: InputEvent) -> void:
	# Touch is emulated as a mouse on the front end.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if event.pressed and _profile < 0:
			picked.emit(_target(event.position))
	elif event is InputEventMouseMotion and _dragging and _profile >= 0:
		if _cab:
			_look -= event.relative * 0.01
			_look.y = clampf(_look.y, -0.7, 1.4)
			_cab_pose()
		else:
			_pivot.rotate_y(event.relative.x * 0.015)


func _target(point: Vector2) -> String:
	var origin := _camera.project_ray_origin(point)
	var ray := _camera.project_ray_normal(point)
	var ground := origin - ray * origin.y / ray.y
	if ground.z < -1.4:
		if ground.x < -2.0:
			return "office"
		return "workshop" if ground.x < 2.2 else "gate"
	if ground.x > -0.9 - 3 * _parked and ground.x < 2.1 and ground.z < 5.4:
		return "truck"
	return "yard"


func _park(career: RefCounted, profile: int, stand: Node3D) -> Truck:
	var truck := TruckScene.instantiate() as Truck
	# Keep the live mast and wheel geometry without running the driving simulation.
	truck.controls_path = ^"."
	truck.freeze = true
	truck.process_mode = Node.PROCESS_MODE_DISABLED
	stand.add_child(truck)
	truck.apply_profile(profile)
	var ride := Truck.PNEUMATIC_RIDE_HEIGHT if profile == Truck.PNEUMATIC else 0.407
	truck.position = Vector3(0, Truck.PROFILES[profile].get("ride_height", ride), 0)
	truck.reset_wheel_pose()
	truck.mast.reset()
	truck.get_node("TruckArt")._process(0.0)
	var kit: Dictionary = career.truck_kit(profile)
	if stand == _pivot:
		_kit = kit
	FleetTrim.apply(truck, profile, kit)
	return truck


func _showroom(career: RefCounted, profile: int) -> void:
	_pivot = Node3D.new()
	_scene.add_child(_pivot)
	_truck = _park(career, profile, _pivot)
	_truck.position.z = 0.6
	_pivot.rotation.y = 2.15
	var radius := 2.65
	if profile == Truck.STARTER:
		radius = 2.1
	elif profile == Truck.HANDLER:
		radius = 5.2
	elif profile == Truck.INDUSTRIAL:
		radius = 4.0
	elif profile == Truck.ROUGH_HEAVY:
		radius = 3.4
	var stage := Kit.Builder.new()
	stage.box(Vector3(0, -0.3, 0), Vector3(90, 0.2, 90), Kit.INK_DEEP)
	stage.cylinder(Vector3(0, -0.1, 0), radius, 0.2, Kit.STEEL, 0, Basis.IDENTITY, 64)
	stage.ring(Vector3(0, 0.012, 0), radius - 0.12, 0.07, Kit.ENAMEL)
	stage.build(_scene, "Turntable")
	_width = radius * 2.12
	_height = radius * 1.55
	var centre := Vector3.UP * radius * 0.36
	_camera.look_at_from_position(centre + Vector3(0, 5, 16), centre)
	_showroom_pose = _camera.global_transform


func _label(at: Vector3, caption: String, scale_m: float, flat := false) -> void:
	var plaque := Kit.label(caption, scale_m, Kit.IVORY, flat, false, false)
	plaque.position = at
	_scene.add_child(plaque)


func _yard(career: RefCounted, sun: DirectionalLight3D) -> void:
	var data: Dictionary = career.company()
	var level := Campaign.stage(data.done, data.get("entry", 1))
	var fittings: Array = data.fittings
	var lights := "Yard lights" in fittings
	_width = 15.0
	_height = 10.0
	_camera.look_at_from_position(Vector3(0, 14, 18), Vector3(0, 1, 0))
	sun.rotation_degrees = Vector3(-34 - 9 * (career.day() % 3), [-52, -32, 43][career.day() % 3], 0)
	if career.day() % 3 == 0:
		sun.light_color = Color("ffc18a")
	var art := Kit.Builder.new()
	art.box(Vector3(0, -0.1, 0), Vector3(80, 0.2, 80), Kit.YARD_CONCRETE)
	for i: int in range(-6, 7, 3):
		art.stripe(Vector3(i, 0, -2), Vector3(i, 0, 8), 0.035, Kit.STEEL)
	art.box(Vector3(0, 1.1, -7.6), Vector3(30, 2.2, 0.2), Kit.INK_LIGHT)
	art.box(Vector3(0, 2.2, -7.6), Vector3(30, 0.12, 0.26), Kit.ENAMEL)
	# Office and service bay share a fascia.
	for i: int in 2:
		var x := -4.4 + i * 4.5
		var h := 3.6 if level >= 4 and i == 1 else 3.0
		art.box(Vector3(x, h / 2, -4), Vector3(4.48, h, 4), Kit.YARD_CONCRETE)
		art.box(Vector3(x, h, -4), Vector3(4.6, 0.2, 4.4), Kit.INK)
		art.box(Vector3(x, h - 0.41, -1.91), Vector3(4.49, 0.7, 0.16), Kit.INK)
		_label(Vector3(x, h - 0.42, -1.8), "OFFICE" if i == 0 else "WORKSHOP", 0.5)
		if "Company stripes" in fittings:
			art.box(Vector3(x, h - 0.8, -1.88), Vector3(4.48, 0.15, 0.12), Kit.TIP)
	art.box(Vector3(-5.68, 1, -1.95), Vector3(0.9, 2, 0.13), Kit.INK_LIGHT)
	for i: int in 3:
		art.box(Vector3(-4.59 + i * 0.82, 1.36, -1.95), Vector3(0.74, 1, 0.15), Color("406781"))
	if 3 in data.done or level > 1:
		art.box(Vector3(-4.4, 3.6, -2.1), Vector3(4.45, 0.99, 0.16), Kit.INK_DEEP)
		var title: String = career.career_name()
		_label(Vector3(-4.4, 3.6, -1.99), title, minf(0.58, 5.0 / maxf(title.length(), 1)))
	art.box(Vector3(0.1, 1.08, -1.94), Vector3(3.56, 2.16, 0.14), Kit.INK_DEEP)
	for row: int in 7:
		art.box(Vector3(0.1, 0.2 + row * 0.3, -1.84), Vector3(3.45, 0.27, 0.1), Kit.STEEL)
	if level >= 3:
		art.box(Vector3(0.1, 2.2, -1.2), Vector3(4.1, 0.13, 1.5), Kit.INK_LIGHT)
		art.box(Vector3(0.1, 2.2, -0.44), Vector3(4.1, 0.15, 0.035), Kit.ENAMEL)
	if "Tool cabinet" in fittings:
		art.box(Vector3(1.7, 0.52, -1.1), Vector3(1, 1.04, 0.6), Kit.TIP)
		for i: int in 4:
			art.box(Vector3(1.7, 0.2 + i * 0.22, -0.78), Vector3(0.8, 0.04, 0.05), Kit.IVORY)
	if level == 5:
		art.box(Vector3(-5, 1, 0), Vector3(3.2, 2, 0.1), Kit.INK)
		_label(Vector3(-5, 1.2, 0.1), "PORT MASON", 0.37)
		_label(Vector3(-5, 0.6, 0.1), "OPEN" if 60 in data.done else "PROJECT", 0.34)
	for x: float in [2.8, 6.45]:
		art.box(Vector3(x, 1.55, -3), Vector3(0.24, 3.1, 0.24), Kit.ENAMEL)
		if lights:
			art.box(Vector3(x, 3.3, -3), Vector3(0.7, 0.4, 0.4), Kit.IVORY)
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(x, 3.3, -2.6)
			lamp.light_color = Color("ffdb97")
			lamp.omni_range = 6.0
			lamp.light_energy = 1.25
			_scene.add_child(lamp)
	art.box(Vector3(4.62, 2.9, -3), Vector3(4, 0.76, 0.29), Kit.INK_DEEP)
	_label(Vector3(4.62, 2.9, -2.83), "GATE", 0.53)
	art.arrow(Vector3(4.62, 0.03, -1), Vector3.FORWARD, 3.3, 0.34, Kit.IVORY)
	var bays := 1 + int(level >= 2) + int("Extra bay" in fittings)
	for i: int in bays + 1:
		var x := 2.1 - i * 3
		art.stripe(Vector3(x, 0.02, 0.4), Vector3(x, 0.02, 5.4), 0.1, Kit.ENAMEL)
	_label(Vector3(4.62, 0.03, 4), "YARD", 0.8, true)
	art.build(_scene, "Depot")
	_pivot = Node3D.new()
	_scene.add_child(_pivot)
	_truck = _park(career, career.truck(), _pivot)
	_pivot.position = Vector3(0.6, 0, 2.5)
	_pivot.rotation.y = 2.7 if career.truck() < Truck.INDUSTRIAL else PI
	_parked = 0
	# The Handler's spreader spans the adjacent stall.
	if career.truck() == Truck.HANDLER:
		return
	for profile: int in data.fleet:
		if _parked >= bays - 1:
			break
		if profile == career.truck() or profile >= Truck.INDUSTRIAL or not career.owns(profile):
			continue
		_parked += 1
		var stand := Node3D.new()
		_scene.add_child(stand)
		_park(career, profile, stand)
		stand.position = Vector3(0.6 - 3 * _parked, 0, 2.5)
		stand.rotation.y = PI
