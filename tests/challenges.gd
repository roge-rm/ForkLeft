extends SceneTree

const Challenges := preload("res://scripts/challenges.gd")
const MAIN := preload("res://scenes/main.tscn")
const Handling := preload("res://scripts/handling.gd")
const Contracts := preload("res://scripts/contracts.gd")
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr(message)


func _run() -> void:
	var options := ConfigFile.new()
	var settings := Handling.read(options)
	var daily := Challenges.daily("2026-12-31", settings)
	var tomorrow := Challenges.daily("2027-01-01", settings)
	_check(daily.course_index != tomorrow.course_index, "A different trial after midnight")
	_check(Challenges.key(daily) == Challenges.key(Challenges.daily("2026-12-31", settings)), "Repeatable daily")
	_check(Challenges.key(daily) != Challenges.key(Challenges.order(daily.course_index, settings)), "Daily record")
	var directory := "/tmp/forkleft-challenge-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_absolute(directory)
	var path := directory.path_join("times.cfg")
	var menu := Challenges.new()
	root.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.setup(func(_job: Dictionary) -> void: pass, func() -> void: pass, settings)
	for index: int in Challenges.COURSES.size():
		Challenges.last_course = index
		menu._draw_page()
		await process_frame
		var job := Challenges.order(index, settings)
		var assist := Challenges.order(index, {"assisted": true})
		_check(Challenges.key(job) != Challenges.key(assist), "Separate assisted records")
		_check(Contracts.equipment_requirement(job, job.profile).is_empty(), "Truck fit " + job.name)
		_check(not job.pickups.is_empty() and job.pickups.size() == job.drops.size(), job.name)
		if index < 4:
			_check(Challenges.medal(job.medals[1], job.medals) == "Silver", "Inclusive silver")
	menu.queue_free()
	for i: int in [0, 3, 6]:
		var game = MAIN.instantiate()
		game.options_path = directory.path_join("options.cfg")
		game.entry_job = game.JobHUD.PAID_SHIFT
		var job := Challenges.order(i, settings)
		game.order = job
		game.story_started.connect(func() -> void:
			Challenges.attach(game, job, directory))
		root.add_child(game)
		game.controls.sound_enabled = false
		for t: int in 10:
			await physics_frame
		var run: Challenges.Run = game.shift.get_node("Challenge")
		_check(not run.captured.is_empty() if i != 6 else run.ghost == null, "Timed runs only")
		_check(Challenges.missed(job, run) == "Incomplete", "Reject unfinished attempt")
		game.shift.delivered = job.pickups.size()
		if i == 0:
			_check(not Challenges.missed(job, run).is_empty(), "Check direction")
			run.reverse = 3.1
		elif i == 3:
			_check(game.holt != null, "Rival is on site")
			game.shift.invoice.crew = "won"
		else:
			_check(not Challenges.missed(job, run).is_empty(), "Require a stop")
			run.braked = true
		_check(Challenges.missed(job, run).is_empty(), "Met skill requirement")
		Challenges.record(game, job, path, directory)
		game.shift.delivered = 0
		if i != 6:
			_check("Personal best" in Challenges.last_result, "Saved best")
			game.restart_story()
			for t: int in 5:
				await physics_frame
			var replay: Challenges.Run = game.shift.get_node("Challenge")
			_check(replay.ghost.has_run(), "Ghost replay")
			DirAccess.remove_absolute(Challenges._path(job, directory))
		game.queue_free()
		for t: int in 5:
			await physics_frame
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(directory)
	print("Challenge checks finished, failed=", failed)
	quit(int(failed))
