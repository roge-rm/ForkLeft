extends SceneTree

const Campaign := preload("res://scripts/campaign.gd")
const Shift := preload("res://scripts/paid_shift.gd")
const Site := preload("res://scripts/story_site.gd")
const Truck := preload("res://scripts/truck.gd")

class Game extends Node3D:
	var shift := Shift.new()
	var truck := RigidBody3D.new()

	func pallet_is_clear(_load: RigidBody3D) -> bool:
		return true


var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr(label)


func run() -> void:
	for id: int in [13, 14, 15, 20, 22, 24, 29, 37, 39, 47, 48, 49, 50, 51, 54]:
		for success: bool in [true, false]:
			var game := Game.new()
			root.add_child(game)
			game.add_child(game.shift)
			game.add_child(game.truck)
			var shift := game.shift
			var job := Campaign.mission(id)
			shift.contract = job
			shift.prepare(false)
			var site := Site.new()
			shift.add_child(site)
			site.setup(game, job)
			check(job.profile >= 0 and Campaign.Board._clear_positions(job), "Invalid route %d" % id)
			check(job.numbers.size() == shift.load_count(), "Bay labels %d" % id)
			if job.has("interval"):
				check("Bonus" in shift.objective(game.truck, 0.0), "Bonus clock %d" % id)
			if id == 39:
				check(site._blockers[0].cargo_kind == "casting", "Move the incorrect casting")
			if id == 51:
				check(site.has_node("AisleBlock"), "Centre blocked")
			if id in [14, 29]:
				check(shift.loads[0].cargo_kind != shift.loads[1].cargo_kind, "Different return cargo")
			var indices := range(shift.load_count())
			if not success and id == 13:
				indices.reverse()
			if not success and job.has("clean_run"):
				shift.warn("post")
			for i: int in indices:
				var load := shift.loads[i]
				if id in [37, 54]:
					check(load.mass <= Truck.rated_capacity(job.profile, load.load_centre), "Weight %d" % id)
					check(is_equal_approx(load.center_of_mass.z, 0.8 - load.load_centre), "Offset %d" % id)
				shift._carried[i] = true
				load.position = job.drops[i]
				load.landing_from = load.position
				if not success:
					load.landing_impact = 1.0
					if job.get("precision", false):
						load.position.x += 0.12
				shift.advance(game, 0.5, 1.0 if success else job.deadline - 1.0)
			shift.settle("Order complete", 5.0, game)
			check(shift.base_complete(), "Completable %d" % id)
			check(shift.invoice.get("event_pay") == (job.skill_pay if success else 0),
				"Skill %d %s %s" % [id, success, shift.invoice])
			game.free()
	print("Work order failures: ", failures)
	quit(mini(failures, 1))
