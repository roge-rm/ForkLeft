extends SceneTree

const Campaign := preload("res://scripts/campaign.gd")
const Economy := preload("res://scripts/career_economy.gd")
const Truck := preload("res://scripts/truck.gd")
const Career := preload("res://scripts/career.gd")
const Handling := preload("res://scripts/handling.gd")


func _initialize() -> void:
	var errors := 0
	var path := "res://build/story-balance-%d.cfg" % Time.get_ticks_usec()
	var career := Career.new(path)
	for preset: String in Handling.PRESETS:
		var config := ConfigFile.new()
		config.set_value("handling", "preset", preset)
		var style := Handling.read(config)
		var done := []
		var cash := 0
		var chapter_cash := []
		var first_trade := -1
		var minutes := 0.0
		while done.size() < 60:
			var choices := Campaign.available(done)
			if choices.is_empty() or choices[0] in done:
				errors += 1
				break
			var id := choices[0]
			var job := career.story_order(id, style)
			done.append(id)
			var legs := [job]
			if id in [44, 58]:
				legs.append(job.next_leg)
			for leg: Dictionary in legs:
				var quote := Economy.equipment_quote(leg, leg.profile, false)
				if leg.target >= leg.deadline or quote.net <= 0 or leg.profile < 0:
					print("Invalid job ", id)
					errors += 1
				cash += 150 if id == 1 else quote.net
				minutes += Economy.estimated_seconds(leg) / 60.0
			if cash >= Economy.price(Truck.COMPACT) - Economy.MINI_TRADE and first_trade < 0:
				first_trade = done.size()
			if id in [11, 22, 33, 44, 55, 60]:
				chapter_cash.append(cash)
			if id == 60:
				if done.size() != 45:
					errors += 1
				print(preset, " · finish in ", done.size(), " jobs, unspent ", chapter_cash,
					", trade after ", first_trade, ", estimated minutes ", roundi(minutes))
		if done.size() != 60 or 60 not in done:
			errors += 1
	DirAccess.remove_absolute(path)
	print("Story balance failures: ", errors)
	quit(mini(1, errors))
