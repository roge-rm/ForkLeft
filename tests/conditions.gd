extends SceneTree

## Shift conditions: the night and rain roll, saving, the card, the night and rain premiums on the
## invoice, the light budget for night shifts at every site and rain at the outdoor sites.

const Main := preload("res://scenes/main.tscn")
const Career := preload("res://scripts/career.gd")
const JobBoard := preload("res://scripts/job_board.gd")
const Economy := preload("res://scripts/career_economy.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Dispatch := preload("res://scripts/dispatch.gd")
const PaidShift := preload("res://scripts/paid_shift.gd")
const Truck := preload("res://scripts/truck.gd")
const Venues := preload("res://scripts/venue_catalogue.gd")
const NightLighting := preload("res://art/kit/night_lighting.gd")
const TruckLights := preload("res://art/kit/truck_lights.gd")
const Rain := preload("res://art/kit/rain.gd")
const RoadPlates := preload("res://art/kit/road_plates.gd")
const Kit := preload("res://art/kit/service_kit.gd")
const Ground := preload("res://art/shaders/yard_ground.gdshader")
const WetGround := preload("res://scripts/wet_ground.gd")
const JobHUD := preload("res://scripts/job_hud.gd")
const Sound := preload("res://scripts/work_audio_clips.gd").Sound
const MAX_LIGHTS := 4
const SITES := [JobBoard.CEDAR, JobBoard.JUNIPER, JobBoard.ALDER, JobBoard.WILLOW, Venues.PINE, Venues.RIVERBEND,
	Venues.NORTHLINE, Venues.FOUNDRY, Venues.GRANITE, Venues.MERIDIAN, Venues.REDSTONE, Venues.PORT_MASON]

var _failures := 0
var _path := "user://conditions-%d.cfg" % Time.get_ticks_usec()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_roll()
	_saving()
	await _night_shift()
	await _lights()
	await _day_after_night()
	await _holt_night()
	await _rain_shift()
	await _rain_sites()
	await _night_elsewhere()
	await _rain_left_mid_shift()
	for suffix: String in ["a", "b", "c", "d"]:
		for extra: String in ["", ".options", ".record"]:
			DirAccess.remove_absolute(_path + suffix + extra)
	print("conditions: %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


func _roll() -> void:
	var fleet := [Truck.STARTER, Truck.COMPACT, Truck.REACH, Truck.PNEUMATIC, Truck.ROUGH_NIMBLE]
	var same := true
	var gated := true
	var counts := {}
	var late := 0
	var late_outdoor := 0
	for seed_value: int in range(1, 41):
		for day: int in range(1, 25):
			var first := JobBoard.generate(day, seed_value, fleet, false, {}, [])
			var again := JobBoard.generate(day, seed_value, fleet, false, {}, [])
			same = same and first.hash() == again.hash()
			for offer: Dictionary in first.values():
				var condition := JobBoard.condition_of(offer)
				counts[condition] = counts.get(condition, 0) + 1
				if day >= JobBoard.NIGHT_DAY:
					late += 1
				if day >= JobBoard.RAIN_DAY and JobBoard.site_of(offer) in JobBoard.RAIN_SITES:
					late_outdoor += 1
				if JobBoard.is_night(offer) and day < JobBoard.NIGHT_DAY:
					gated = false
				if JobBoard.is_rain(offer) and (day < JobBoard.RAIN_DAY or JobBoard.site_of(offer) not in JobBoard.RAIN_SITES):
					gated = false
				if offer.has("condition") and offer.condition == JobBoard.DAY:
					gated = false
	var nights: int = counts.get(JobBoard.NIGHT, 0) + counts.get(JobBoard.NIGHT_RAIN, 0)
	var rains: int = counts.get(JobBoard.RAIN, 0) + counts.get(JobBoard.NIGHT_RAIN, 0)
	print("conditions roll: %s, night %.2f of offers from day %d, rain %.2f of outdoor offers from day %d" % [
		JSON.stringify(counts), float(nights) / late, JobBoard.NIGHT_DAY, float(rains) / late_outdoor, JobBoard.RAIN_DAY])
	_expect(same, "The roll is the same for the same seed and day")
	_expect(gated, "Night only from Day 8, rain only from Day 10 at outdoor sites, day is never saved")
	_expect(float(nights) / late > 0.12 and float(nights) / late < 0.28, "About one shift in five is a night shift")
	_expect(rains > 0, "Rain rolls at outdoor sites")
	for contract: Dictionary in Contracts.BOOK.values():
		_expect(JobBoard.condition_of(contract) == JobBoard.DAY, "Authored work is day work: " + str(contract.get("id")))


## Night premium priced with the offer, saved with a booking and absent from old offers.
func _saving() -> void:
	var found := _find(JobBoard.CEDAR, JobBoard.NIGHT)
	var offer: Dictionary = found.board[found.id]
	var quoted: int = offer.callout + offer.rate * offer.pickups.size()
	_expect(offer.condition_pay == roundi(quoted * 0.15 / 10.0) * 10 and offer.condition_pay > 0,
		"Night pays 15% of the quoted gross")
	_expect(Economy.condition_pay(offer, offer.pickups.size()) == offer.condition_pay
		and Economy.condition_pay(offer, offer.pickups.size() + 1) == offer.condition_pay
		and Economy.condition_pay(offer, 0) == 0, "The premium follows loads delivered and stops at the offer's own")
	_save(found, "a")
	var career := Career.new(_path + "a")
	_expect(career.error == OK and career.accept(found.id) == OK, "A night shift books")
	var reopened := Career.new(_path + "a")
	var saved := reopened.contract_for(found.id)
	_expect(reopened.error == OK and reopened.accepted() == found.id and JobBoard.is_night(saved)
		and saved.condition_pay == offer.condition_pay, "A booked night shift keeps its condition and premium")
	# An offer from before conditions: no condition, no premium, still a valid board.
	var old := found.duplicate(true)
	for each: Dictionary in old.board.values():
		each.erase("condition")
		each.erase("condition_pay")
	_save(old, "b")
	var before := Career.new(_path + "b")
	var plain := before.contract_for(found.id)
	_expect(before.error == OK and JobBoard.condition_of(plain) == JobBoard.DAY and Economy.condition_pay(plain, 3) == 0,
		"Old offers load as day shifts")
	var bad := found.duplicate(true)
	bad.board[found.id].condition = "fog"
	_save(bad, "c")
	_expect(Career.new(_path + "c").error != OK, "An unknown condition is not a valid save")


## A night shift: the card, the lights, the invoice line and settlement.
func _night_shift() -> void:
	var found := _find(JobBoard.CEDAR, JobBoard.NIGHT)
	var offer: Dictionary = found.board[found.id]
	var game := await _open(found, "d")
	_expect(game.hud._job_condition.visible and game.hud._condition_text.text.begins_with("Night shift")
		and game.hud._condition_text.text.contains(Economy.money(offer.condition_pay)) and game.hud._condition_icon.night,
		"The card shows Night with the premium")
	var listed := false
	for button: Button in game.hud._contract_buttons:
		listed = listed or (button.visible and _texts(button).contains("· Night"))
	_expect(listed, "The board list says Night")
	game.start_or_restart()
	await _steps(3)
	var quote: Dictionary = game.shift.quote
	_expect(game.truck.get_node(NodePath(TruckLights.NODE)).visible, "The truck lights are on")
	_expect(_count_lights(game) <= MAX_LIGHTS, "No more than four lights at Cedar")
	var count: int = game.shift.load_count()
	await _deliver(game, 0, count)
	await _until(func() -> bool: return game.phase == Dispatch.Phase.FINISHED, 20.0)
	var receipt := game.career.pending_invoice()
	var plain: int = offer.callout + count * offer.rate + receipt.bonus - quote.running - quote.transport
	_expect(receipt.get("condition_pay") == offer.condition_pay and receipt.net == plain + offer.condition_pay,
		"Settlement adds the premium once: %s vs %d + %d" % [str(receipt.get("net")), plain, offer.condition_pay])
	_expect(game.hud._clock.text.contains("Night premium  " + Economy.money(offer.condition_pay)),
		"The invoice shows the night premium line")
	_close(game)


## Night at every site stays inside the light budget.
func _lights() -> void:
	for site: String in SITES:
		var found := _find(site, JobBoard.NIGHT)
		if found.is_empty():
			_expect(false, "No offer found at " + site)
			continue
		var game := await _open(found, "d")
		game.start_or_restart()
		await _steps(3)
		var count := _count_lights(game)
		var culled: Array = game._active_layout().get_meta(NightLighting.CULLED, [])
		print("night lights at %s: %d on, %d site lamps faked" % [site, count, culled.size()])
		_expect(count <= MAX_LIGHTS, "No more than four lights at " + site)
		_expect(game._active_layout().has_node(NodePath(NightLighting.NIGHT_NODE)), "Night lamps at " + site)
		_close(game)


## Holt's truck on a two-crew night shift has its lamps and spot but no light of its own.
func _holt_night() -> void:
	var found := _find("", JobBoard.NIGHT, true)
	if found.is_empty():
		_expect(false, "No two-crew offer found")
		return
	var game := await _open(found, "d")
	game.start_or_restart()
	await _steps(3)
	var lights: Node3D = game.holt.truck.get_node(NodePath(TruckLights.NODE))
	var count := _count_lights(game)
	print("night lights on a two-crew shift at %s: %d" % [JobBoard.site_of(found.board[found.id]), count])
	_expect(lights.visible and not lights.get_node("Headlight").visible and count <= MAX_LIGHTS,
		"Holt's truck is lit without a real light")
	_close(game)


## A day shift after a night one puts back the site lamps, the sun and the sky.
func _day_after_night() -> void:
	var found := _find(JobBoard.CEDAR, JobBoard.NIGHT)
	var game := await _open(found, "d")
	var environment: Environment = game.get_node("WorldEnvironment").environment
	game.start_or_restart()
	await _steps(3)
	var day_energy: float = environment.get_meta(NightLighting.DAY_SETTINGS, {"energy": -1.0}).energy
	_expect(environment.sky == NightLighting.night_sky(), "Night has its own sky")
	var swapped: Array = game.warehouse.get_meta(NightLighting.DARK_GLASS, [])
	print("indoor night at Cedar: ambient %.2f (day %.2f), %d glass surfaces dark" % [environment.ambient_light_energy,
		day_energy, swapped.size()])
	_expect(environment.ambient_light_energy < day_energy * 0.5 and not game.get_node("Sun").visible,
		"Indoors at night the ambient light drops and there is no sun")
	_expect(swapped.size() > 0 and _night_glass(game.warehouse) == swapped.size(),
		"Indoors at night the windows show the dark outside")
	game._reset_job(0, false)
	await _steps(3)
	var lights: Node3D = game.truck.get_node(NodePath(TruckLights.NODE))
	_expect(environment.sky != NightLighting.night_sky() and environment.sky != null and game.get_node("Sun").visible and not lights.visible
		and not game.warehouse.has_node(NodePath(NightLighting.NIGHT_NODE))
		and not game.warehouse.has_meta(NightLighting.CULLED), "Practice after a night shift is a day again")
	_expect(is_equal_approx(environment.ambient_light_energy, day_energy) and _night_glass(game.warehouse) == 0
		and not game.warehouse.has_meta(NightLighting.DARK_GLASS), "The day puts back the ambient light and the window glass")
	_close(game)


## Surfaces under `root` showing the dark night glass.
func _night_glass(root: Node) -> int:
	var count := 0
	for found: Node in root.find_children("*", "MeshInstance3D", true, false):
		var art := found as MeshInstance3D
		for surface: int in art.get_surface_override_material_count():
			if art.get_surface_override_material(surface) == NightLighting.night_glass():
				count += 1
	return count


## A rain shift at Juniper: the card, the rain, puddles, plates, wet grip and sound, the invoice
## line, then a dry day again in Practice.
func _rain_shift() -> void:
	var found := _find(JobBoard.JUNIPER, JobBoard.RAIN)
	var offer: Dictionary = found.board[found.id]
	var game := await _open(found, "d")
	_expect(game.hud._job_condition.visible and game.hud._condition_text.text.begins_with("Rain shift")
		and game.hud._condition_icon.rain and not game.hud._condition_icon.night, "The card shows Rain")
	var listed := false
	for button: Button in game.hud._contract_buttons:
		listed = listed or (button.visible and _texts(button).contains("· Rain"))
	_expect(listed, "The board list says Rain")
	var environment: Environment = game.get_node("WorldEnvironment").environment
	game.start_or_restart()
	game.controls.sound_enabled = true
	await _steps(20)
	var layout: Node3D = game._active_layout()
	var site := layout.get_node_or_null(NodePath(Rain.NODE))
	var plates := RoadPlates.of(layout)
	_expect(site != null and site.has_node("Streaks") and site.get_node("Puddles").get_child_count() >= 4
		and plates != null and plates.get_child_count() >= 1, "Rain, puddles and road plates at Juniper")
	if site != null and plates != null:
		print("rain at Juniper: %d streaks, %d puddles, %d plates" % [site.get_node("Streaks").amount,
			site.get_node("Puddles").get_child_count(), plates.get_child_count()])
		for puddle: Node3D in site.get_node("Puddles").get_children() + plates.get_children():
			for at: Vector3 in offer.pickups + offer.drops:
				_expect(Vector2(puddle.global_position.x, puddle.global_position.z).distance_to(Vector2(at.x, at.z))
					> RoadPlates.WORK_CLEARANCE, "Puddles and plates stay off the work")
	var sky := environment.sky.sky_material as ShaderMaterial
	_expect(sky != null and sky.get_shader_parameter("rain") == true and environment.fog_enabled,
		"Rain has cloud cover and haze")
	_expect(game.camera_rig.camera.has_node(NodePath(Rain.CAB_NODE)), "Cab view has drops on the guard")
	_expect(game.feedback.rain and game.feedback._loops[Sound.RAIN].playing, "The rain loop plays")
	var floor: Node = game.yard.get_node("YardFloor")
	_expect(game.truck._rain_grip(floor, Vector3(30, 0, 0)) < 1.0 and floor.has_meta(WetGround.RAIN)
		and not (floor.get_meta(WetGround.RAIN) as WetGround).is_empty(), "Rain lowers grip, more on paint and plates")
	if site != null and plates != null:
		var water: Node3D = site.get_node("Puddles").get_child(0)
		var beside := water.global_position + Vector3(0, -0.019, 0)
		var wet: WetGround = floor.get_meta(WetGround.RAIN)
		var spot: Array = plates.spots[0]
		_expect(wet.in_puddle(beside) and wet.grip_at(beside, floor) < wet.grip_at(beside + Vector3(4, 0, 4), floor)
			and wet.grip_at(beside, floor) >= WetGround.PUDDLE_FLOOR * 0.999, "A puddle lowers grip, with a floor")
		_expect(is_equal_approx(wet.grip_at(spot[0] + Vector3(0.2, 0, 0.1), floor), WetGround.STEEL), "A road plate is slippery in rain")
	_expect(_count_lights(game) <= MAX_LIGHTS, "No more than four lights in rain at Juniper")
	game.controls.sound_enabled = false
	var count: int = game.shift.load_count()
	await _deliver(game, 0, count)
	await _until(func() -> bool: return game.phase == Dispatch.Phase.FINISHED, 20.0)
	var receipt := game.career.pending_invoice()
	_expect(receipt.get("condition_pay") == offer.condition_pay and offer.condition_pay > 0
		and game.hud._clock.text.contains("Rain premium  " + Economy.money(offer.condition_pay)),
		"The invoice shows the rain premium line")
	game._reset_job(0, false)
	await _steps(3)
	_expect(not layout.has_node(NodePath(Rain.NODE)) and not game.warehouse.has_node(NodePath(Rain.NODE))
		and not game.camera_rig.camera.has_node(NodePath(Rain.CAB_NODE)) and not game.feedback.rain
		and environment.sky != Rain.overcast_sky() and environment.sky != null and not environment.fog_enabled
		and not game.yard.get_node("YardFloor").has_meta(WetGround.RAIN), "Practice after rain is dry again")
	_close(game)
	_expect(JobHUD.condition_name({"condition": JobBoard.NIGHT_RAIN}) == "Night and rain"
		and JobHUD.condition_name({"condition": JobBoard.RAIN}) == "Rain", "Rain names its premium line")


## Rain and night rain at each outdoor site keep the light budget; a day shift there is dry.
func _rain_sites() -> void:
	for site: String in JobBoard.RAIN_SITES:
		for condition: String in [JobBoard.RAIN, JobBoard.NIGHT_RAIN]:
			var found := _find(site, condition)
			if found.is_empty():
				_expect(false, "No offer found at " + site)
				continue
			var game := await _open(found, "d")
			game.start_or_restart()
			await _steps(6)
			var layout: Node3D = game._active_layout()
			var rain := layout.get_node_or_null(NodePath(Rain.NODE))
			var count := _count_lights(game)
			var plates := RoadPlates.of(layout)
			print("%s at %s: %d lights, %d puddles, %d plates" % [condition, site, count,
				rain.get_node("Puddles").get_child_count() if rain != null else -1,
				plates.get_child_count() if plates != null else 0])
			if site in RoadPlates.SITES:
				_expect(plates != null and plates.get_child_count() >= 1, "Road plates at " + site)
			_expect(rain != null and rain.get_node("Puddles").get_child_count() >= 3, "Rain and puddles at " + site)
			_expect(count <= MAX_LIGHTS, "No more than four lights in %s at %s" % [condition, site])
			_expect((condition == JobBoard.NIGHT_RAIN) == layout.has_node(NodePath(NightLighting.NIGHT_NODE)),
				"Night rain is dark, day rain is not at " + site)
			_close(game)
	var dry := _find(JobBoard.WILLOW, JobBoard.DAY)
	var game := await _open(dry, "d")
	game.start_or_restart()
	await _steps(6)
	_expect(not game._active_layout().has_node(NodePath(Rain.NODE)) and not game.feedback.rain, "A day shift is dry")
	_close(game)
	await _willow_mud()
	await _plates_all_weather()


## Willow's mud is slicker in rain, and grip tires win some of it back.
func _willow_mud() -> void:
	for condition: String in [JobBoard.DAY, JobBoard.RAIN]:
		var game := await _open(_find(JobBoard.WILLOW, condition), "d")
		game.start_or_restart()
		await _steps(6)
		var mud: Node = game._active_layout().get_node("Mud")
		var at := Vector3(4.2, 0.0, 0.0)
		var grip: float = game.truck._ground_grip(mud, Truck.PROFILES[game.truck.profile_index]) * game.truck._rain_grip(mud, at)
		game.truck.wet_grip = Truck.GRIP_TIRES_WET
		game.truck.loose_grip = Truck.GRIP_TIRES_LOOSE
		var tires: float = game.truck._ground_grip(mud, Truck.PROFILES[game.truck.profile_index]) * game.truck._rain_grip(mud, at)
		print("Willow mud grip, %s: %.3f, with grip tires %.3f" % [condition, grip, tires])
		if condition == JobBoard.RAIN:
			_expect(is_equal_approx(game.truck._rain_grip(mud, at) / Truck.GRIP_TIRES_WET, WetGround.MUD)
				and tires > grip, "Willow's mud is slicker in rain, less so on grip tires")
			_expect(game._active_layout().get_node(NodePath(Rain.NODE)).get_node("Puddles").get_child_count() >= 3,
				"Willow has puddles in rain")
		else:
			_expect(game.truck._rain_grip(mud, at) == 1.0, "Willow's mud is dry on a day shift")
		_close(game)


## Road plates are at the outdoor yards in all weather, at the same spots for the same shift.
func _plates_all_weather() -> void:
	for site: String in RoadPlates.SITES:
		var spots := []
		for condition: String in [JobBoard.DAY, JobBoard.RAIN, JobBoard.DAY]:
			var game := await _open(_find(site, condition), "d")
			game.start_or_restart()
			await _steps(6)
			var plates := RoadPlates.of(game._active_layout())
			_expect(plates != null and plates.get_child_count() >= 1, "Road plates at %s, %s" % [site, condition])
			if plates != null:
				spots.append(str(plates.spots))
				var floor := game._active_layout().find_children("*", "StaticBody3D", true, false)[0]
				if condition == JobBoard.DAY and not plates.spots.is_empty():
					_expect(game.truck._rain_grip(floor, plates.spots[0][0] + Vector3(0.2, 0, 0.1)) == 1.0, "Dry plates grip like the slab")
			_close(game)
		_expect(spots.size() == 3 and spots[0] == spots[1] and spots[1] == spots[2],
			"Plates at %s sit at the same spots in day and rain" % site)


func _count_lights(game: Node) -> int:
	var count := 0
	for found: Node in game.find_children("*", "Light3D", true, false):
		if (found as Light3D).is_visible_in_tree():
			count += 1
	return count


func _texts(node: Node) -> String:
	var text := ""
	if node is Label or node is Button:
		text += node.text + "\n"
	for child: Node in node.get_children():
		text += _texts(child)
	return text


## A night shift at Cedar, then a day job in the yard: Cedar's own lamps come back on and its
## night fixtures go.
func _night_elsewhere() -> void:
	var found := _find(JobBoard.CEDAR, JobBoard.NIGHT)
	var game := await _open(found, "d")
	game.start_or_restart()
	await _steps(3)
	var cedar: Node3D = game._active_layout()
	_expect(cedar.has_node(NodePath(NightLighting.NIGHT_NODE)), "Cedar is lit for night")
	var yard_job := -1
	for index: int in game.jobs.size():
		if game.jobs[index].get("yard", false):
			yard_job = index
			break
	_expect(yard_job >= 0, "There is a yard job")
	game._reset_job(yard_job, false)
	await _steps(3)
	_expect(game._active_layout() != cedar, "The yard job is at another layout")
	var dark := 0
	for found_light: Node in cedar.find_children("*", "Light3D", true, false):
		if not (found_light as Light3D).visible:
			dark += 1
	_expect(not cedar.has_node(NodePath(NightLighting.NIGHT_NODE)) and not cedar.has_meta(NightLighting.CULLED)
		and dark == 0, "A night layout is put back after a day job somewhere else, %d lamps still off" % dark)
	_close(game)


## Leaving a rain shift for the main menu, then Practice: no paint or floor anywhere looks wet.
func _rain_left_mid_shift() -> void:
	var found := _find(JobBoard.JUNIPER, JobBoard.RAIN)
	var game := await _open(found, "d")
	game.start_or_restart()
	await _steps(6)
	_expect(_wettest(game._active_layout()) == 1.0, "The rain site looks wet")
	_expect(_wettest_paint() == 0.0, "Rain leaves the shared paint dry")
	_close(game)
	game = await _open(found, "d")
	game._reset_job(0, true)
	await _steps(3)
	_expect(_wettest(game.warehouse) == 0.0 and _wettest(game.yard) == 0.0 and _wettest_paint() == 0.0,
		"Practice after leaving a rain shift has dry paint and floors")
	_close(game)


## The highest wetness on any paint, floor or ground material under `root`.
func _wettest(root: Node) -> float:
	var most := 0.0
	for found: Node in root.find_children("*", "MeshInstance3D", true, false):
		var art := found as MeshInstance3D
		if art.mesh == null:
			continue
		for surface: int in art.mesh.get_surface_count():
			var made := art.get_active_material(surface) as ShaderMaterial
			if made != null and (Kit.is_paint(made) or made.shader == Kit.FLOOR or made.shader == Ground):
				var wet: Variant = made.get_shader_parameter("wetness")
				most = maxf(most, float(wet) if wet != null else 0.0)
	return most


func _wettest_paint() -> float:
	var most := 0.0
	for made: ShaderMaterial in Kit._paints.values():
		var wet: Variant = made.get_shader_parameter("wetness")
		most = maxf(most, float(wet) if wet != null else 0.0)
	return most


## A priced board with an offer at the site, set to the condition. Crew finds a two-crew offer anywhere.
func _find(site: String, condition: String, crew := false) -> Dictionary:
	var fleet := range(Truck.PROFILES.size())
	for seed_value: int in range(1, 400):
		var day := 8 + seed_value % 40
		var board := JobBoard.generate(day, seed_value, fleet, true, {}, [])
		for id: String in board:
			var offer: Dictionary = board[id]
			if (JobBoard.site_of(offer) == site or crew) and offer.get("two_crew", false) == crew and JobBoard.event_of(offer).is_empty() \
					and (site != JobBoard.CEDAR or _clean(offer)):
				offer.condition = condition
				for each: Dictionary in board.values():
					Economy.price_offer(each)
				return {"board": board, "id": id, "day": day, "seed": seed_value, "fleet": fleet,
					"truck": _truck_for(offer)}
	return {}


func _clean(offer: Dictionary) -> bool:
	return offer.pickups.size() >= 2 and not offer.has("closure") and not offer.get("dock_check_in", false) \
		and not offer.get("stack", false) and (offer.pickups + offer.drops).all(func(at: Vector3) -> bool: return at.y == 0.0)


func _truck_for(offer: Dictionary) -> int:
	for profile: int in Truck.PROFILES.size():
		if Contracts.equipment_requirement(offer, profile).is_empty():
			return profile
	return Truck.STARTER


func _save(found: Dictionary, suffix: String) -> void:
	var board: Dictionary = found.board
	var seen := {}
	for offer: Dictionary in board.values():
		seen[offer.signature] = true
	var state := {"day": found.day, "cash": 500000, "accepted": "", "receipts": [], "invoice_pending": false,
		"economy_version": Economy.VERSION, "save_version": Career.SAVE_VERSION, "clients": {}, "messages": [],
		"board_version": Career.BOARD_VERSION, "board_seed": found.seed, "seen_jobs": seen, "recent_jobs": [],
		"board": board.duplicate(true), "offers": board.keys(), "invoice_shift": {},
		"fleet": found.fleet, "truck": found.truck}
	var save := ConfigFile.new()
	save.set_value("career", "state", state)
	save.save(_path + suffix)


func _open(found: Dictionary, suffix: String) -> Dispatch:
	_save(found, suffix)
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


func _deliver(game: Dispatch, from: int, to: int) -> void:
	for index: int in range(from, mini(to, game.shift.loads.size())):
		if game.shift._status[index] == PaidShift.LoadStatus.ACCEPTED:
			continue
		Delivery.reset_body(game.shift.loads[index], game.shift.contract.drops[index] + Vector3.UP * 0.002, false)
		var landed := func() -> bool:
			return game.shift._status[index] == PaidShift.LoadStatus.ACCEPTED or game.phase != Dispatch.Phase.RUNNING
		await _until(landed, 3.0)


func _close(game: Dispatch) -> void:
	root.remove_child(game)
	game.free()


func _until(done: Callable, seconds: float) -> void:
	for step: int in roundi(seconds * 60.0):
		if done.call():
			return
		await physics_frame


func _steps(count: int) -> void:
	for index: int in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
