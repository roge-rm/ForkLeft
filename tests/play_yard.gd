extends SceneTree

const Yard := preload("res://scripts/play_yard.gd")
const MAIN := preload("res://scenes/main.tscn")
var failed := false
var job := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr(message)


func _run() -> void:
	var menu := Yard.new()
	menu.save_path = "/tmp/forkleft-yard-test-%d.cfg" % Time.get_ticks_usec()
	root.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.setup(func(order: Dictionary) -> void: job = order, func() -> void: pass)
	for i: int in Yard.SITES.size():
		menu._site = i
		menu._show_page()
		_check(menu._profile >= 0, "Available truck for site %d" % i)
		await process_frame
	menu._site = Yard.SITES.find(37)
	menu._mass = 1
	menu._show_page()
	menu._start()
	_check(job.masses == [3450.0, 2700.0, 2150.0], "Half-weight Redstone loads")
	_check(Yard.valid_grid({55: Vector2i.ZERO, 42: "old", 43: Vector2i(-5, 1)}).is_empty(), "Safe spawn")
	for i: int in 3:
		var grid := Yard.course(i)
		_check(grid == Yard.valid_grid(grid), "Playable template")
		var lot := Node3D.new()
		root.add_child(lot)
		var targets: Array[RigidBody3D] = []
		Yard._build_lot(lot, grid, targets)
		_check(targets.size() == Yard.cost(grid), "Object budget")
		lot.free()
	menu._mode = 1
	for i: int in Yard.STOCK.size():
		menu._stock = i
		menu._edit(i)
	menu._tool = 1
	menu._edit(0)
	menu._tool = 2
	menu._edit(0)
	menu._edit(8)
	_check(menu._layout[8] == Vector2i(0, 1), "Duplicate keeps rotation")
	menu._store_layout()
	menu._slot = 1
	menu._tool = 3
	menu._edit(8)
	menu._store_layout()
	menu._start()
	var restored := Yard.new()
	restored.save_path = menu.save_path
	root.add_child(restored)
	restored.setup(func(_order: Dictionary) -> void: pass, func() -> void: pass)
	_check(job.sandbox and job.grid.size() == 8 and restored._layout == job.grid, "Saved sandbox")
	restored._slot = 0
	restored._load_layout()
	_check(restored._layout.size() == 9, "Saved layouts are independent")
	var path := menu.save_path
	menu.free()
	restored.free()
	var game = MAIN.instantiate()
	game.order = job
	game.entry_job = game.JobHUD.PAID_SHIFT
	game.options_path = menu_path()
	game.story_started.connect(func() -> void: Yard.attach(game, job))
	root.add_child(game)
	game.controls.sound_enabled = false
	for i: int in 15:
		await physics_frame
	_check(game.shift.has_node("PlayYard"), "Active playground")
	_check(game.truck.position.distance_to(job.start) < 0.5, "Truck stayed on the lot")
	var overlay: CanvasLayer = game.shift.get_node("PlayYard").get_child(-2)
	Yard._open_editor(game, overlay, job, path)
	var editor: Yard = overlay.get_node("EditYard")
	_check(paused, "Pause the truck while editing")
	editor._edit(9)
	editor._start()
	_check(not paused and job.grid.has(9), "Apply changes and restart")
	DirAccess.remove_absolute(path)
	for i: int in 5:
		await physics_frame
	_check(game.shift.has_node("PlayYard"), "Reset yard")
	game.queue_free()
	for i: int in 5:
		await physics_frame
	await process_frame
	print("Play yard finished, failed=", failed)
	quit(int(failed))


func menu_path() -> String:
	return "/tmp/forkleft-yard-options-%d.cfg" % Time.get_ticks_usec()
