extends SceneTree

const Campaign := preload("res://scripts/campaign.gd")
const Career := preload("res://scripts/career.gd")
const Contracts := preload("res://scripts/contracts.gd")

var errors := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		errors += 1
		print("FAIL ", what)


func _initialize() -> void:
	var path := "res://build/campaign-%d.cfg" % Time.get_ticks_usec()
	var career := Career.new(path, "Test")
	var sites := {}
	var kinds := {}
	for id: int in range(1, 61):
		var job := Campaign.mission(id)
		var message := "%d %s" % [id, job.name]
		var n: int = job.pickups.size()
		sites[Campaign.Board.site_of(job)] = true
		kinds[job.kind] = true
		check(n > 0 and n == job.drops.size() and n == job.numbers.size(), message)
		check(Campaign.Board._clear_positions(job), "layout " + message)
		check(job.profile >= 0 and Contracts.equipment_requirement(job, job.profile).is_empty(), "truck " + message)
		check(career.book_story(id, {}) == OK, "book " + message)
		var active: Dictionary = career.company().active
		if active.is_empty():
			break
		check(career.book_story(id, {}) != OK, "can't replace " + message)
		n = active.pickups.size()
		var receipt := {"delivered": n, "total": n, "time": 60.0, "charges": 0,
			"stars": 3, "net": 100, "losses": [], "reason": "Order complete"}
		check(career.finish_story(active.booking_id, receipt) == OK, "finish " + message)
		career = Career.new(path)
		if id in [44, 58]:
			var leg: Dictionary = career.company().active
			check(leg.profile != active.profile and leg.has("first_leg"), "handover " + message)
			check(career.finish_story(active.booking_id, receipt) != OK, "cannot repeat leg")
			receipt.total = leg.pickups.size()
			receipt.delivered = receipt.total
			check(career.finish_story(leg.booking_id, receipt) == OK, "second truck " + message)
			career = Career.new(path)
		check(career.error == OK and id in career.company().done, "reload " + message)
		check(career.finish_story(active.booking_id, receipt) != OK, "duplicate " + message)
		check(career.acknowledge_story() == OK, "acknowledge " + message)
	check(sites.size() == 12 and kinds.size() == 8, "sites and jobs")
	check(Campaign.available(career.company().done).is_empty(), "all done")
	check(career.cash() == 6250, "cash")
	DirAccess.remove_absolute(path)
	print("Campaign checks: ", errors, " failures. Sites ", sites.size(), ", types ", kinds.size())
	quit(mini(1, errors))
