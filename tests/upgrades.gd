extends SceneTree

## Dealer upgrades on a shift: fork camera, fork laser, blue spot, grip tires, quiet drive and paint
## on a truck that has them, and none of them on the same truck without.

const Main := preload("res://scenes/main.tscn")
const Career := preload("res://scripts/career.gd")
const JobBoard := preload("res://scripts/job_board.gd")
const Economy := preload("res://scripts/career_economy.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const Truck := preload("res://scripts/truck.gd")
const RackFrame := preload("res://scripts/rack_frame.gd")
const SafetyWalk := preload("res://scripts/safety_walk.gd")
const TruckLights := preload("res://art/kit/truck_lights.gd")
const TruckPaint := preload("res://art/kit/truck_paint.gd")
const ForkCamera := preload("res://art/kit/fork_camera.gd")
const ForkLaser := preload("res://art/kit/fork_laser.gd")
const Rain := preload("res://art/kit/rain.gd")
const Sound := preload("res://scripts/work_audio_clips.gd").Sound
const PROFILE := Truck.COUNTERBALANCE

var _failures := 0
var _path := "user://upgrades-%d.cfg" % Time.get_ticks_usec()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var found := _find()
	_expect(not found.is_empty(), "A Cedar day shift for the LPG can be found")
	if not found.is_empty():
		await _fitted(found)
		await _bare(found)
	for suffix: String in ["a", "b"]:
		for extra: String in ["", ".options", ".record"]:
			DirAccess.remove_absolute(_path + suffix + extra)
	print("upgrades: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


func _fitted(found: Dictionary) -> void:
	var game := await _open(found, "a", {PROFILE: {"upgrades": Economy.UPGRADES.keys(), "paint": 1}})
	var truck: RigidBody3D = game.truck
	_expect(_painted(truck) == TruckPaint.colour(PROFILE, 1), "The truck wears its new paint at Dispatch")
	game.start_or_restart()
	await _steps(5)
	_expect(_painted(truck) == TruckPaint.colour(PROFILE, 1), "The truck wears its new paint on the shift")

	# Fork camera: only in cab view, small, following the forks.
	game.camera_rig.set_cab_view(false)
	await _steps(2)
	_expect(truck.get_node_or_null(NodePath(ForkCamera.NODE)) == null, "No fork camera in chase view")
	game.camera_rig.set_cab_view(true)
	await _steps(4)
	var camera := truck.get_node_or_null(NodePath(ForkCamera.NODE))
	_expect(camera != null, "The fork camera is there in cab view")
	if camera != null:
		var picture := camera.get_node(^"Picture") as Control
		_expect(_cab_rain_layers() & camera.eye.cull_mask == 0
			and _cab_rain_layers() & game.camera_rig.camera.cull_mask != 0,
			"Cab rain drops show in the main view and not in the fork camera")
		_expect(picture.visible and camera.view.size == ForkCamera.RENDER_SIZE
			and camera.view.size.x * camera.view.size.y <= 256 * 144, "The fork camera shows a small picture while driving")
		for size: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 720)]:
			root.size = size
			await _steps(4)
			_expect(_clear_of_controls(game, picture.get_global_rect()),
				"The fork camera picture is clear of the controls and the shift panel at %s" % size)
		var before: Vector3 = camera.eye.global_position
		game.mast.height += 0.8
		game.mast.side_shift = 0.08
		game.mast.tilt = -0.1
		game.mast._update_shapes()
		await _steps(6)
		var moved: Vector3 = truck.global_transform.affine_inverse() * camera.eye.global_position \
			- truck.global_transform.affine_inverse() * before
		# Tilting forward drops the tips by about 0.1 m of the 0.8 m lift.
		_expect(moved.y > 0.6 and absf(moved.x - 0.08) < 0.02, "The fork camera rises and shifts with the forks (%s)" % moved)
		var pitch: float = (truck.global_basis.inverse() * -camera.eye.global_basis.z).y
		_expect(pitch < -0.15, "The fork camera tilts with the mast")
		game.mast.reset()
	game.camera_rig.set_cab_view(false)
	await _steps(2)
	_expect(truck.get_node_or_null(NodePath(ForkCamera.NODE)) == null, "The fork camera goes away in chase view")

	# Fork laser: a line on a rack.
	var laser := truck.get_node_or_null(NodePath(ForkLaser.NODE))
	_expect(laser != null, "The truck has its fork laser")
	if laser != null:
		var hit := await _aim_at_rack(game, laser)
		_expect(not hit.is_empty() and laser.line.visible
			and laser.line.global_position.distance_to(hit.position) < 0.02, "The fork laser draws its line on a rack")

	# Blue spot by day.
	_expect(not JobBoard.is_night(game.shift.contract), "The shift is a day shift")
	var lights := truck.get_node_or_null(NodePath(TruckLights.NODE))
	_expect(lights != null and lights.blue_showing() and not lights._headlight.visible and not lights._beacon.visible,
		"The blue spot shows by day without the night lamps")
	_expect(truck.blue_spot and SafetyWalk.stop_range(truck) == SafetyWalk.BLUE_SPOT_RANGE
		and SafetyWalk.BLUE_SPOT_RANGE > SafetyWalk.STOP_RANGE, "The inspector stops further out for a blue spot")
	_expect(await _inspector_stops(game, 4.2), "The inspector stands still for a blue spot 4.2 m away")

	# Grip tires and quiet drive.
	_expect(truck.wet_grip == Truck.GRIP_TIRES_WET and truck.wet_grip > 1.0 and truck.loose_grip > 1.0,
		"Grip tires raise wet and loose grip")
	var gravel := StaticBody3D.new()
	gravel.set_meta("ground", &"gravel")
	var gripping: float = truck._ground_grip(gravel, Truck.PROFILES[PROFILE])
	truck.loose_grip = 1.0
	_expect(gripping > truck._ground_grip(gravel, Truck.PROFILES[PROFILE]), "Grip tires hold better on gravel")
	truck.loose_grip = Truck.GRIP_TIRES_LOOSE
	gravel.free()
	_expect(game.feedback.quiet_drive, "Quiet drive is on")
	var quiet := _engine_level(game)
	game.feedback.quiet_drive = false
	var loud := _engine_level(game)
	game.feedback.quiet_drive = true
	_expect(quiet > 0.0 and quiet < loud * 0.6, "Quiet drive lowers the engine (%.3f against %.3f)" % [quiet, loud])
	_close(game)


func _bare(found: Dictionary) -> void:
	var game := await _open(found, "b", {})
	var truck: RigidBody3D = game.truck
	game.start_or_restart()
	await _steps(5)
	game.camera_rig.set_cab_view(true)
	await _steps(4)
	_expect(truck.get_node_or_null(NodePath(ForkCamera.NODE)) == null, "No fork camera without the upgrade")
	_expect(truck.get_node_or_null(NodePath(ForkLaser.NODE)) == null, "No fork laser without the upgrade")
	var lights := truck.get_node_or_null(NodePath(TruckLights.NODE))
	_expect(lights == null or not lights.blue_showing(), "No blue spot by day without the upgrade")
	_expect(not truck.blue_spot and SafetyWalk.stop_range(truck) == SafetyWalk.STOP_RANGE, "The inspector stops at the usual range")
	_expect(not await _inspector_stops(game, 4.2), "The inspector walks on with a plain truck 4.2 m away")
	_expect(truck.wet_grip == 1.0 and truck.loose_grip == 1.0 and not game.feedback.quiet_drive,
		"Standard tires and drive noise")
	_expect(_painted(truck) == Color.TRANSPARENT, "Factory paint")
	_close(game)


## True when an inspector `gap` metres ahead of the truck stays put for half a second.
func _inspector_stops(game: Dispatch, gap: float) -> bool:
	var truck: RigidBody3D = game.truck
	var ahead := -truck.global_basis.z.slide(Vector3.UP).normalized()
	var side := ahead.cross(Vector3.UP)
	var start := truck.global_position + ahead * gap - side * 2.0
	start.y = 0.0
	var walk := SafetyWalk.new({"route": [start, start + side * 6.0], "start": 0.0, "length": 100.0})
	game.shift.add_child(walk)
	walk.tick(0.0, 0.0, truck)
	var from := walk.inspector.global_position
	for frame: int in 30:
		walk.tick(1.0 / 60.0, 0.1, truck)
	var moved := walk._line.distance_to(start)
	game.shift.remove_child(walk)
	walk.free()
	return moved < 0.01 and from.distance_to(start) < 0.01


## Steady engine level after a second at idle, with the effects on.
func _engine_level(game: Dispatch) -> float:
	var feedback = game.feedback
	feedback._update_truck_mix(1.0, true, false, false, false, 0.0)
	return feedback._levels[Sound.IDLE]


## Turns the truck to face a rack and finds a fork height where the laser lands on it.
func _aim_at_rack(game: Dispatch, laser: Node) -> Dictionary:
	var racks: Array[RackFrame] = []
	_collect_racks(game, racks)
	_expect(not racks.is_empty(), "The site has racks")
	var ride: float = game.truck.global_position.y
	for rack: RackFrame in racks:
		for quarter: int in 4:
			var heading := quarter * PI * 0.5
			var facing := Basis(Vector3.UP, heading) * Vector3.FORWARD
			var at := rack.global_position - facing * 3.6
			at.y = ride
			Delivery.reset_body(game.truck, at, true, heading)
			for step: int in 18:
				game.mast.height = 0.1 + step * 0.1
				game.mast._update_shapes()
				await physics_frame
				var hit: Dictionary = laser.aim()
				if hit.get("collider") is RackFrame:
					return hit
	return {}


func _collect_racks(node: Node, found: Array[RackFrame]) -> void:
	for child: Node in node.get_children():
		if child is RackFrame and (child as Node3D).is_visible_in_tree():
			found.append(child)
		_collect_racks(child, found)


func _clear_of_controls(game: Dispatch, rect: Rect2) -> bool:
	var screen := game.get_viewport().get_visible_rect()
	if not screen.encloses(rect):
		return false
	for region: Rect2 in game.controls._regions.values():
		if rect.intersects(region):
			return false
	return not rect.intersects(game.hud._race_header.get_global_rect())


## The livery colour on the truck's visible bodywork, or clear for factory paint.
func _painted(truck: RigidBody3D) -> Color:
	var livery: String = TruckPaint.PALETTES[truck.profile_index][0]
	var stack: Array[Node] = [truck.get_node(^"TruckArt")]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Node3D and not (node as Node3D).visible:
			continue
		var piece := node as MeshInstance3D
		if piece != null and piece.mesh != null:
			for surface: int in piece.mesh.get_surface_count():
				var base := piece.mesh.surface_get_material(surface)
				if base != null and base.resource_name == livery:
					var coat := piece.get_surface_override_material(surface) as BaseMaterial3D
					return Color.TRANSPARENT if coat == null else coat.albedo_color
		stack.append_array(node.get_children())
	return Color.BLACK


func _find() -> Dictionary:
	var fleet := [Truck.COMPACT, PROFILE]
	for seed_value: int in range(1, 300):
		var board := JobBoard.generate(20, seed_value, fleet, true, {}, [])
		for id: String in board:
			var offer: Dictionary = board[id]
			if JobBoard.site_of(offer) == JobBoard.CEDAR and not offer.get("two_crew", false) \
					and JobBoard.event_of(offer).is_empty() and not offer.has("closure") \
					and Contracts.equipment_requirement(offer, PROFILE).is_empty():
				offer.erase("condition")
				for each: Dictionary in board.values():
					Economy.price_offer(each)
				return {"board": board, "id": id, "seed": seed_value, "fleet": fleet}
	return {}


func _open(found: Dictionary, suffix: String, garage: Dictionary) -> Dispatch:
	var board: Dictionary = found.board
	var seen := {}
	for offer: Dictionary in board.values():
		seen[offer.signature] = true
	var state := {"day": 20, "cash": 5000, "accepted": "", "receipts": [], "invoice_pending": false,
		"economy_version": Economy.VERSION, "save_version": Career.SAVE_VERSION, "clients": {}, "messages": [],
		"board_version": Career.BOARD_VERSION, "board_seed": found.seed, "seen_jobs": seen, "recent_jobs": [],
		"board": board.duplicate(true), "offers": board.keys(), "invoice_shift": {},
		"fleet": found.fleet, "truck": PROFILE, "garage": garage}
	var save := ConfigFile.new()
	save.set_value("career", "state", state)
	save.save(_path + suffix)
	var game := Main.instantiate() as Dispatch
	game.career_path = _path + suffix
	game.options_path = _path + suffix + ".options"
	game.best_path = _path + suffix + ".record"
	root.add_child(game)
	game.controls.sound_enabled = false
	await _steps(3)
	_expect(game.career.error == OK, "The career opens")
	game.select_contract(found.id)
	await _steps(3)
	return game


func _close(game: Dispatch) -> void:
	root.remove_child(game)
	game.free()


## Render layers of the cab rain quad, from rain set up on a scratch site.
func _cab_rain_layers() -> int:
	var environment := Environment.new()
	var sun := DirectionalLight3D.new()
	var site := Node3D.new()
	var view := Camera3D.new()
	Rain.apply(environment, sun, site, view, [], [], 1, false)
	var cab := view.get_node_or_null(NodePath(Rain.CAB_NODE)) as VisualInstance3D
	var layers := cab.layers if cab != null else 0
	Rain.clear(environment, sun, view)
	for node: Node in [sun, site, view]:
		node.free()
	return layers


func _steps(count: int) -> void:
	for index: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
