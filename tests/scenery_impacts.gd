extends SceneTree

const Main := preload("res://scenes/main.tscn")
const Rack := preload("res://scripts/rack_frame.gd")
const Carton := preload("res://scripts/breakable_carton.gd")

var _game
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Main.instantiate()
	_game.best_path = "user://scenery-test-%d.cfg" % Time.get_ticks_usec()
	_game.options_path = _game.best_path + ".options"
	root.add_child(_game)
	_game.select_job(0)
	await _steps(3)
	_game.controls.sound_enabled = false
	await _lift_stock()
	await _rack_collapse()
	await _rack_chain()
	await _carton_drop()
	await _yard_barrier()
	if _failures == 0:
		print("Scenery passed: lifting rack stock and a barrier, rack collapse, carton fracture, chain impact and reset.")
	quit(mini(_failures, 1))


func _lift_stock() -> void:
	await _start()
	var stock := _body_at(_game.warehouse.racks, Vector3(2.69, 0.002, -1.50))
	_position_truck(Vector3(0.22, 0.407, -1.50), -PI * 0.5)
	_game.controls.brake = false
	_game.controls.drive = 0.23
	for frame: int in 220:
		if _game.truck.position.x > 0.99:
			break
		await physics_frame
	_brake()
	await _steps(20)
	_game.controls.lift = 1.0
	await _steps(43)
	_game.controls.lift = 0.0
	_expect(stock.position.y > 0.20 and stock.position.distance_to(Vector3(2.69, 0.3, -1.5)) < 0.45,
		"Normal fork movement lifts stock from the floor, pallet at %s" % stock.position)


func _rack_collapse() -> void:
	await _start()
	var props: Node3D = _game.warehouse.racks
	var rack := props.get_node("EastRack2") as Rack
	var stock := _body_at(props, Vector3(3.71, 1.097, -3.50))
	var cartons: Array[Carton] = []
	for prop: Node in props.get_children():
		if prop is Carton:
			var pose: Transform3D = prop.get_meta("spawn_pose")
			if pose.origin.x > 2.0 and absf(pose.origin.z + 3.5) < 0.4:
				cartons.append(prop)
	_position_truck(Vector3(-1.82, 0.407, -3.50), -PI * 0.5)
	_game.controls.lift = 1.0
	await _steps(170)
	for carton: Carton in cartons:
		_expect(carton.fragments.is_empty(), "Cartons rest intact on the shelf before impact")
	_game.controls.lift = 0.0
	_game.controls.brake = false
	_game.controls.drive = 1.0
	for frame: int in 160:
		if not rack.fragments.is_empty():
			break
		await physics_frame
	_game.controls.drive = -0.65
	var rack_lean := 1.0
	for frame: int in 250:
		rack_lean = minf(rack_lean, rack.basis.y.y)
		await physics_frame
	_expect(not rack.fragments.is_empty(), "A hard fork strike breaks the rack's supports")
	_expect(rack_lean < 0.87, "Truck impact tips the first rack, lowest up dot %.3f" % rack_lean)
	_expect(stock.position.y < 0.75, "The tipping rack spills a shelf pallet, at %s" % stock.position)
	await _start()
	_expect(rack.position.distance_to(Vector3(3.2, 0, -3.50)) < 0.03 and rack.basis.y.y > 0.99
		and stock.position.distance_to(Vector3(3.71, 1.097, -3.50)) < 0.03 and rack.fragments.is_empty(),
		"Restart restores a tipped frame and its shelf stock")
	for carton: Carton in cartons:
		_expect(carton.fragments.is_empty() and carton.collision_layer != 0, "Restart restores fractured cartons")


func _rack_chain() -> void:
	await _start()
	var props: Node3D = _game.warehouse.racks
	var rack := props.get_node("EastReceivingRack1") as Rack
	var next_rack := props.get_node("EastReceivingRack2") as Rack
	var next_stock := _body_at(props, Vector3(2.69, 1.097, -7.50))
	_position_truck(Vector3(3.41, 0.407, -13.65), PI)
	_game.controls.lift = 1.0
	await _steps(158)
	_game.controls.lift = 0.0
	_game.controls.brake = false
	_game.controls.drive = 1.0
	for frame: int in 160:
		if not rack.fragments.is_empty():
			break
		await physics_frame
	_brake()
	await _steps(150)
	var farthest_tine := -INF
	for tip: Vector3 in _game.mast.tine_tips():
		farthest_tine = maxf(farthest_tine, tip.z)
	_expect(farthest_tine < -8.6, "The truck stays clear of the second rack")
	_expect(rack.position.distance_to(Vector3(3.2, 0, -9.5)) > 0.20
		and next_rack.position.distance_to(Vector3(3.2, 0, -7.5)) > 0.12
		and next_stock.position.distance_to(Vector3(2.69, 1.097, -7.5)) > 0.14,
		"The first rack moves the second rack and its stock by contact")


func _carton_drop() -> void:
	await _start()
	for prop: Node in _game.warehouse.racks.get_children():
		if prop is Carton:
			var spawn: Transform3D = prop.get_meta("spawn_pose")
			# Isolate the shelf-height fall from anything that might cushion the landing.
			_game._reset_body(prop, Vector3(-6.0, spawn.origin.y, 2.0), false)
			await _steps(80)
			_expect(prop.fragments.size() == 2, "A shelf carton breaks on a clear fall to the floor")
			await _start()
			_expect(prop.fragments.is_empty() and prop.collision_layer != 0,
				"Restart restores the fractured carton")
			return
	_expect(false, "The warehouse has breakable shelf cartons")


func _yard_barrier() -> void:
	_game.select_job(2)
	await _steps(3)
	await _start()
	var props := _game.yard.get_node("Props") as Node3D
	var barrier := _body_at(props, Vector3(37.4, 0, -2.45))
	_position_truck(Vector3(37.4, 0.407, -0.45), 0.0)
	_game.controls.brake = false
	_game.controls.drive = 0.22
	for frame: int in 100:
		if _game.truck.position.z < -0.88:
			break
		await physics_frame
	_brake()
	await _steps(20)
	_game.controls.lift = 1.0
	await _steps(48)
	_game.controls.lift = 0.0
	_expect(barrier.position.y > 0.17, "Forks can lift a yard barrier, at %s" % barrier.position)
	await _start()
	_expect(barrier.position.is_equal_approx(Vector3(37.4, 0, -2.45)), "Restart restores the yard barrier")


func _body_at(parent: Node3D, at: Vector3) -> RigidBody3D:
	for child: Node in parent.get_children():
		var pose: Transform3D = child.get_meta("spawn_pose")
		if pose.origin.is_equal_approx(at):
			return child
	assert(false, "Missing scenery at %s" % at)
	return null


func _start() -> void:
	_game.start_or_restart()
	await _steps(5)


func _position_truck(at: Vector3, yaw: float) -> void:
	_game.truck.freeze = true
	_game.truck.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	_game.truck.linear_velocity = Vector3.ZERO
	_game.truck.angular_velocity = Vector3.ZERO
	_game.truck.freeze = false
	_game.truck.sleeping = false
	_brake()


func _brake() -> void:
	_game.controls.drive = 0.0
	_game.controls.brake = true


func _steps(count: int) -> void:
	for step: int in count:
		await physics_frame


func _expect(ok: bool, label: String) -> void:
	if not ok:
		printerr(label)
		_failures += 1
