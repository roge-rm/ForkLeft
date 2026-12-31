extends SceneTree

const Front := preload("res://scripts/front_end.gd")
const Career := preload("res://scripts/career.gd")
var menu: Front
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(800, 450)
	var path := "res://build/company-layout-%d.cfg" % Time.get_ticks_usec()
	menu = preload("res://scenes/front_end.tscn").instantiate()
	menu.career_path = path
	menu.options_path = path + ".options"
	root.add_child(menu)
	menu._finish_splash()
	await screen("home")
	menu._show_settings()
	await screen("settings")
	menu._show_home()
	menu._slot_career = Career.new(path, "West Yard")
	var data := menu._slot_career.company()
	data.done = range(1, 61)
	menu._slot_career._save_company(data, 27500)
	menu._show_home()
	await screen("returning")
	menu._depot()
	await screen("depot")
	menu._work_orders(55)
	await screen("order")
	menu._regional_map()
	await screen("region")
	menu._slot_career.fit_trim(2, "stripes")
	menu._showroom(2)
	await screen("dealer")
	menu._book_page()
	await screen("book")
	menu._challenges()
	await screen("challenge")
	menu._yard(true)
	await screen("yard")
	menu._show_slot()
	await screen("slot")
	menu._credits()
	await screen("terminal")
	menu._options.set_value("play", "Larger type", true)
	menu._options.set_value("play", "High contrast", true)
	menu._work_orders(58)
	await screen("handover")
	menu._slot_career.book_story(1, {})
	menu._launch_story()
	for i: int in 14:
		await physics_frame
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/forkleft-layout-driving.png")
	menu._game._finish_shift("Clocked out")
	for i: int in 22:
		await physics_frame
	await screen("receipt")
	menu.queue_free()
	await process_frame
	for file: String in [path, path + ".options"]:
		DirAccess.remove_absolute(file)
	print("Layout failures: ", errors)
	quit(mini(1, errors))


func screen(title: String) -> void:
	for i: int in 6:
		await process_frame
	var size := menu._page.size
	print(title, " ", size)
	if size.x > root.size.x or size.y > root.size.y:
		errors += 1
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/forkleft-layout-" + title + ".png")
