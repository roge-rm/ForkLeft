extends SceneTree

const Port := preload("res://art/kit/port_mason.gd")
const Venues := preload("res://scripts/venue_catalogue.gd")
const Shift := preload("res://scripts/paid_shift.gd")
const Campaign := preload("res://scripts/campaign.gd")
const Site := preload("res://scripts/story_site.gd")

class Crew extends Node:
	var delivered := 0
	var plan := [1, 2]
	var pause := 50.0

class Game extends Node3D:
	var holt := Crew.new()

	func pallet_is_clear(_load: RigidBody3D) -> bool:
		return true

	var shift := Shift.new()
	var truck := RigidBody3D.new()

	func _ready() -> void:
		add_child(holt)
		add_child(shift)
		add_child(truck)
		truck.freeze = true


var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		failures += 1


func run() -> void:
	for id: int in [1, 3, 8, 9, 12, 13, 17, 18, 23, 29, 31, 36, 37, 41, 46, 52, 56, 57, 58, 59, 60]:
		var game := Game.new()
		root.add_child(game)
		var job := Campaign.mission(id)
		check(Campaign.Board._clear_positions(job) and job.profile >= 0, "Layout %d" % id)
		game.shift.contract = job
		game.shift.prepare(false)
		var site := Site.new()
		game.add_child(site)
		site.setup(game, job)
		match id:
			1:
				check(site._van != null, "Van is waiting")
				site.finish()
				await create_timer(1.6).timeout
				check(site._shutter.scale.y > 0.99 and site._van.position.x < -6, "Van leaves")
			3:
				check(site._blockers.size() == 2 and not site._blockers[0].freeze, "Loose blockers")
			8:
				game.shift._status[0] = Shift.LoadStatus.ACCEPTED
				game.shift.delivered = 1
				site._physics_process(0.01)
				check(not game.shift.loads[0].visible and site._work_left > 39.0, "Line consumes stock")
				site._physics_process(41.0)
				check(not site._signal.visible and not game.shift.consume_stock(0), "Line stops")
			17, 23:
				site._physics_process(1.0)
				var door := site._doors[0]
				game.truck.position = door.position
				site._physics_process(1.0)
				check(door.scale.y < 0.03, "Door opens when approaching")
			18:
				check(site.has_node("AisleBlock"), "Spill blocks aisle")
			41:
				check(site._blockers[0].is_in_group("empty_containers"), "Movable cover")
			46:
				check(site._blockers.size() == 3, "Stage the displaced stock")
			52:
				game.holt.set_physics_process(true)
				for i: int in game.shift.loads.size():
					game.shift.loads[i].position = job.drops[i]
				check(game.shift.advance(game, 0.5, 0.5).is_empty() and not game.shift.base_complete(),
					"Wait for the second lane")
				game.holt.delivered = 2
				check(game.shift.advance(game, 0.5, 1.0) == "Both lanes clear", "Finish together")
				game.shift.settle("Both lanes clear", 1.0, game, {"loads": 2})
				check(game.shift.invoice.crew_bonus > 0 and game.shift.invoice.crew == "Both lanes clear", "Team bonus")
			56, 57, 58, 59, 60:
				check(site.has_node("Quay"), "Terminal stage")
				for stage: int in range(56, id):
					check(site.has_node("Terminal%d" % stage), "Existing terminal")
				site.finish()
				check(site.has_node("Terminal%d" % id), "Next terminal stage")
				var platform: Node3D = site.get_node("Terminal56")
				var west_edge: float = platform.position.x - Venues.SITES[Venues.PORT_MASON].x - 6.5
				check(west_edge > Port.TRACK_X + 2.19, "Terminal clears the rail siding")
		game.free()
	print("Story site failures: ", failures)
	quit(mini(1, failures))
