extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Dispatch := preload("res://scripts/dispatch.gd")
const Shell := preload("res://art/kit/receiving_shell.gd")
const Truck := preload("res://scripts/truck.gd")
const Delivery := preload("res://scripts/delivery.gd")
const ContractMap := preload("res://scripts/contract_map.gd")
const AudioBank := preload("res://audio/worksite.res")
const Sound := preload("res://scripts/work_audio_clips.gd").Sound

var _game: Dispatch
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(960, 540)
	for sound: int in [Sound.IDLE, Sound.POWER, Sound.PUMP, Sound.LOWER,
			Sound.ROLL, Sound.SCRUB, Sound.VENT, Sound.AIR, Sound.ELECTRIC]:
		var loop: AudioStreamWAV = AudioBank.clip(sound)
		var data := loop.data
		var loop_end_byte := loop.loop_end * 2
		_expect(data.size() >= loop_end_byte + 2
			and data.decode_s16(loop_end_byte) == data.decode_s16(0),
			"The audio mixer can read the frame at loop_end before wrapping")
	_game = Main.instantiate()
	_game.options_path = "user://receiving-warehouse-%d.cfg" % Time.get_ticks_usec()
	root.add_child(_game)
	_game.hud.action_pressed.emit()
	await _steps(28)
	if "--island-stock" in OS.get_cmdline_user_args():
		await _check_island_stock()
		_game.queue_free()
		await process_frame
		if _failures == 0:
			print("Cedar island stock stays supported and remains movable.")
		quit(mini(_failures, 1))
		return
	var feedback = _game.feedback
	_expect(feedback._levels[Sound.IDLE] == 0.0 and feedback._levels[Sound.ELECTRIC] == 0.0 and feedback._levels[Sound.PUMP] == 0.0
		and feedback._levels[Sound.VENT] > 0.10, "Parked Mini Electric has ventilation and no motor idle")
	var frame := _game.get_world_3d().direct_space_state
	var open := frame.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(Shell.DOCK.x, 1.0, 9.8), Vector3(Shell.DOCK.x, 1.0, 12.0), 1))
	var header := frame.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(Shell.DOCK.x, Shell.DOCK_HEIGHT + 0.15, 9.8),
		Vector3(Shell.DOCK.x, Shell.DOCK_HEIGHT + 0.15, 12.0), 1))
	var slab := frame.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(Shell.DOCK.x, 1.0, 12.0), Vector3(Shell.DOCK.x, -0.3, 12.0), 1))
	var court := frame.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(Shell.RAMP_X, 1.0, 17.0), Vector3(Shell.RAMP_X, -0.7, 17.0), 1))
	var grade := frame.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(Shell.RAMP_X, 1.0, 12.55), Vector3(Shell.RAMP_X, -0.7, 12.55), 1))
	_expect(open.is_empty() and not header.is_empty() and header.collider.name == &"DockHeader"
		and not slab.is_empty() and slab.collider.name == &"TrailerDeck",
		"Open dock has a clear doorway, header collision and a trailer deck flush with the floor")
	_expect(not court.is_empty() and court.collider.name == &"CourtSlab"
		and not grade.is_empty() and grade.collider.name == &"VehicleRamp"
		and is_equal_approx(court.position.y, Shell.ROAD_Y)
		and absf(grade.position.y - Shell.ROAD_Y * 0.5) < 0.01,
		"The vehicle ramp connects the warehouse to the lower court")
	_expect(_game.warehouse.has_node("PackingBench") and _game.warehouse.has_node("LoadingCourt"),
		"Paid warehouse shows packing and loading areas")
	var inbound: Array = _game.shift.contract.pickups
	_expect(inbound[0].z == inbound[1].z and inbound[1].z == inbound[2].z,
		"First three receiving pallets start together in the inbound lane")
	var map := ContractMap.new()
	map.show_site(_game.shift.contract)
	var map_area := Rect2(4, 3, 150, 125)
	_expect(map_area.has_point(map._point(inbound[0], map_area)),
		"The Job board map includes north receiving")
	map.free()
	var jack := _game.get_node("World/DockEquipment/PalletJack") as RigidBody3D
	_expect(not jack.freeze and is_equal_approx(jack.mass, 72.0), "Pallet jack is movable dock equipment")
	var jack_at := jack.position
	jack.apply_central_impulse(Vector3.LEFT * 60.0)
	var drop := _game.shift.loads[4]
	Delivery.reset_body(drop, Shell.DOCK + Vector3(0, 0.002, 1.1), false)
	await _steps(12)
	_expect(jack.position.distance_to(jack_at) > 0.035 and not drop.cargo_damaged
		and _game.shift._written_off.is_empty(), "Loose equipment moves and apron freight stays recoverable")
	Delivery.reset_body(drop, Vector3(Shell.RAMP_X, Shell.ROAD_Y + 0.002, 17.0), false)
	await _steps(18)
	_expect(absf(drop.position.y - Shell.ROAD_Y) < 0.03 and _game.shift._written_off.is_empty(),
		"An intact pallet at the lower court grade is still recoverable")

	var front := _game.truck.get_node("Wheels/FrontLeft/Tire") as Node3D
	var rear := _game.truck.get_node("Wheels/RearLeft/Tire") as Node3D
	var front_art := front.get_node("MiniDriveTire/Body") as MeshInstance3D
	var rear_art := rear.get_node("MiniSteerTire/Body") as MeshInstance3D
	_expect(is_equal_approx(front_art.get_aabb().size.x, Truck.STARTER_FRONT_RADIUS * 2.0)
		and is_equal_approx(rear_art.get_aabb().size.x, Truck.STARTER_REAR_RADIUS * 2.0)
		and absf(front.global_position.y - Truck.STARTER_FRONT_RADIUS) < 0.015
		and absf(rear.global_position.y - Truck.STARTER_REAR_RADIUS) < 0.015,
		"Smaller rear steering tires and larger front drive tires both sit on the floor")

	await _capture("warehouse-chase")
	_game.camera_rig.set_cab_view(true)
	await _steps(2)
	_expect(_game.controls.fork_cues.size() == 2, "Cab view can see both fork cues")
	await _capture("warehouse-cab")
	_game.camera_rig.set_cab_view(false)
	_game.camera_rig.yaw = PI - 0.55
	_game.camera_rig.pitch = 0.36
	await _steps(2)
	await _capture("warehouse-dock")
	if "--captures-only" in OS.get_cmdline_user_args():
		_game.camera_rig.set_process(false)
		var from := _game.truck.position + Vector3(-3.6, 1.25, -0.95)
		var target := _game.truck.position + Vector3(0, 0.40, -0.40)
		_game.camera_rig.camera.look_at_from_position(from, target)
		await _capture("warehouse-truck")
		DirAccess.remove_absolute(_game.options_path)
		_game.queue_free()
		await create_timer(0.10).timeout
		quit(mini(_failures, 1))
		return
	_game.camera_rig.set_cab_view(true)

	var load := _game.shift.loads[0]
	_game.controls.drive = 0.33
	await _steps(26)
	_expect(feedback._levels[Sound.ELECTRIC] > 0.025 and feedback._levels[Sound.ROLL] > 0.01,
		"Travel brings up the drive and rolling layers")
	for step: int in 300:
		if _game.truck.position.z < load.position.z + 1.30:
			break
		await physics_frame
	_game.controls.drive = 0.0
	_game.controls.brake = true
	await _steps(25)
	_game.controls.lift = 1.0
	await _steps(40)
	_expect(load.tine_truck == _game.truck and feedback._levels[Sound.PUMP] > 0.31
		and feedback._levels[Sound.LOWER] == 0.0, "Manually lifting a loaded pallet raises the hydraulic pump mix")
	_game.controls.lift = -1.0
	await _steps(20)
	_expect(feedback._levels[Sound.LOWER] > 0.17, "Lowering opens the return sound")
	_game.controls.lift = 0.0

	Delivery.reset_body(drop, Vector3(6.65, 2.2, -4.70), false)
	await _steps(62)
	_expect(drop.cargo_damaged and feedback._variant.has(Sound.WOOD) and feedback._variant.has(Sound.CARTON),
		"A dropped contract load produces wood impact and carton damage cues")
	Delivery.reset_body(_game.truck, Vector3(Shell.DOCK.x - 1.72 - _game.mast.half_spacing, 0.407, 7.9), false)
	_game.truck.rotation.y = PI
	_game.mast.reset()
	_game.controls.brake = true
	_game.controls.lift = 1.0
	await _steps(9)
	_game.controls.lift = 0.0
	_game.controls.brake = false
	_game.controls.drive = 0.52
	await _steps(76)
	_game.controls.drive = 0.0
	_expect(feedback._variant.has(Sound.STEEL), "A fork striking a dock post triggers the steel cue")

	_game.hud.sound_pressed.emit()
	await _steps(30)
	_expect(feedback._levels[Sound.ELECTRIC] == 0.0 and feedback._levels[Sound.VENT] == 0.0,
		"Effects mute silences both the truck and warehouse")
	_game._clock_out_shift()
	_game.hud.dispatch_pressed.emit()
	await _steps(4)
	_expect(jack.transform.is_equal_approx(jack.get_meta("spawn_pose")) and jack.freeze, "Dispatch restores loose equipment to its spawn")
	_check_radio()
	DirAccess.remove_absolute(_game.options_path)
	_game.queue_free()
	await process_frame
	await process_frame
	if _failures == 0:
		print("Receiving warehouse passed: dock geometry, props, cab cues, working mix, impact cues and radio shuffle.")
	quit(mini(_failures, 1))


func _check_radio() -> void:
	var radio = _game._radio
	_expect(_game.hud._music.visible == radio.has_tracks(), "Music control appears when the game has tracks")
	var tones: Array[AudioStream] = [AudioBank.clip(Sound.WOOD), AudioBank.clip(Sound.STEEL), AudioBank.clip(Sound.CARTON)]
	radio._tracks = tones
	radio._queue.clear()
	radio._previous = -1
	for round: int in 3:
		var played := {}
		for slot: int in tones.size():
			var previous: int = radio._previous
			var next: int = radio._peek_next()
			_expect(not played.has(next) and next != previous,
				"Shuffle plays each track once and avoids immediate repeats")
			played[next] = true
			radio._previous = next
			radio._queue.pop_front()
	radio._fade_length = 2.0
	radio._fade_left = 2.0
	radio._process(1.0)
	_expect(is_equal_approx(radio._players[0].volume_db, radio._players[1].volume_db),
		"Both songs play at the midpoint of the fade")
	radio._process(1.0)
	_expect(radio._current == 1 and not radio._players[0].playing,
		"At the end of a crossfade the outgoing deck stops")


func _check_island_stock() -> void:
	var pallets: Array[RigidBody3D] = []
	var cartons: Array[RigidBody3D] = []
	for child: Node in _game.warehouse.racks.get_children():
		var stock := child as RigidBody3D
		if stock == null:
			continue
		var spawn: Transform3D = stock.get_meta("spawn_pose")
		if absf(spawn.origin.x - 3.2) > 0.7 or absf(spawn.origin.z - 4.8) > 1.0 or spawn.origin.y < 1.2:
			continue
		if str(stock.name).begins_with("StockPallet"):
			pallets.append(stock)
		elif str(stock.name).begins_with("StockCarton"):
			cartons.append(stock)
		stock.sleeping = false
	_expect(pallets.size() == 4 and cartons.size() == 8, "The Cedar island starts with four raised pallets")
	await _steps(120)
	for stock: RigidBody3D in pallets + cartons:
		var spawn: Transform3D = stock.get_meta("spawn_pose")
		_expect(not stock.freeze and stock.position.distance_to(spawn.origin) < 0.07 and stock.basis.y.y > 0.98,
			"The Cedar island stock stays level on the deck after waking")
	if not pallets.is_empty():
		var pallet := pallets[0]
		var origin := pallet.position
		pallet.apply_central_impulse(Vector3.LEFT * 190.0)
		await _steps(54)
		_expect(pallet.position.x < origin.x - 0.22, "Raised pallets still slide when struck")


func _capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_expect(image.save_png(ProjectSettings.globalize_path("res://build/m2-" + label + ".png")) == OK,
		"Saved screenshot for " + label)


func _steps(count: int) -> void:
	for step: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
