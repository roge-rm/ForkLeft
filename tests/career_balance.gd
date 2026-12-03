extends SceneTree

const Career := preload("res://scripts/career.gd")
const Board := preload("res://scripts/job_board.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Economy := preload("res://scripts/career_economy.gd")
const Truck := preload("res://scripts/truck.gd")
const Venues := preload("res://scripts/venue_catalogue.gd")
const Pallet := preload("res://scripts/pallet.gd")
const SHIFTS := 180
const STRATEGIES := {
	"starter": [],
	"trade": [Truck.COMPACT, Truck.REACH, Truck.COUNTERBALANCE, Truck.ROUGH_NIMBLE, Truck.INDUSTRIAL],
	"keep_mini": [Truck.COMPACT, Truck.STAND_UP, Truck.PNEUMATIC, Truck.ROUGH_HEAVY, Truck.HANDLER],
	"highest_net": [Truck.REACH, Truck.ROUGH_HEAVY, Truck.INDUSTRIAL, Truck.HANDLER],
	"losses": [Truck.COMPACT, Truck.COUNTERBALANCE, Truck.REACH, Truck.ROUGH_NIMBLE, Truck.STAND_UP],
}

# Average truck wear per shift worked. Every strategy scrapes now and then; a shift with lost
# stock adds DAMAGE_WEAR on top. A truck under Economy.WEAR_FLOOR is serviced after the shift.
const WEAR := {"starter": 1, "trade": 1, "keep_mini": 1, "highest_net": 1, "losses": 1}
const DAMAGE_WEAR := 8


class SimCareer extends Career:
	func _init(seed_value: int) -> void:
		_state = {"day": 1, "cash": 0, "accepted": "", "receipts": [], "invoice_pending": false,
			"economy_version": Economy.VERSION}
		_setup_board(_state)
		_state.board_seed = seed_value
		_new_board(_state)

	func _commit(next: Dictionary) -> Error:
		_state = next
		return OK


var specialist_families := _specialist_families()
var stats := {}
var supply := {}
var sites := {}
var families := {}
var repeated := 0
var dead_days := 0
var thin_days := 0
var reserve_days := 0
var thin_starter_days := 0
var novel := 0
var total_offers := 0
var short_boards := 0
var invalid := 0
var quotes := {}
var family_minutes := {}
var shortest := {}
var longest := {}
var worst_writeoff := {}
var stars := {}
var late_targets := 0
var target_share := [INF, 0.0]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var runs := 20 if args.is_empty() else int(args[0])
	_check_reserve()
	_check_trailer()
	_check_fleet_rotation()
	var seed_value := 20483
	for strategy: String in STRATEGIES:
		for index: int in runs:
			_simulate(strategy, seed_value)
			seed_value += 7919
		print(strategy, " ", JSON.stringify(stats[strategy]))
	print("Boards ", JSON.stringify({"days": runs * STRATEGIES.size() * SHIFTS, "offers": total_offers,
		"exact_repeats": repeated, "unbookable_layouts": invalid, "dead_days": dead_days,
		"under_three_bookable": thin_days, "under_three_starter": thin_starter_days,
		"short_boards": short_boards, "reserve_days": reserve_days, "novel_offers": novel}))
	print("Sites ", JSON.stringify(sites))
	print("Families ", JSON.stringify(families))
	print("Specialist supply ", JSON.stringify(supply))
	print("Ownership break-even ", JSON.stringify(_payback()))
	print("Quote totals ", JSON.stringify(quotes))
	print("Net per estimated minute ", JSON.stringify(family_minutes))
	print("Worst net ", JSON.stringify(shortest))
	print("Best net ", JSON.stringify(longest))
	print("Worst full write-off ", JSON.stringify(worst_writeoff))
	print("Stars ", JSON.stringify(stars))
	print("Targets ", JSON.stringify({"scale": Economy.TARGET_SCALE, "not_under_deadline": late_targets,
		"lowest_share_of_deadline": target_share[0], "highest_share_of_deadline": target_share[1]}))
	quit(int(repeated + invalid + dead_days + late_targets > 0))


func _simulate(strategy: String, seed_value: int) -> void:
	var game := SimCareer.new(seed_value)
	var purchases: Array = STRATEGIES[strategy]
	var purchase_days := {}
	var visits := {}
	var seen := {}
	var recent := []
	var minimum_cash := 0
	var first_week := {}
	var damaged := 0
	var services := 0
	var service_cost := 0
	for day: int in range(1, SHIFTS + 1):
		var selected := ""
		var best := -INF
		var bookable := 0
		var starter := 0
		var reserve := false
		var board_profiles := {}
		var board_traits := []
		for id: String in game.offers():
			var offer := game.contract_for(id)
			var preview := game.quote(id, true)
			var quote := game.quote(id)
			var site := Board.site_of(offer)
			total_offers += 1
			var signature := Board.signature(offer)
			repeated += int(seen.has(signature))
			seen[signature] = true
			novel += int(Board._novelty(offer.traits, recent, board_traits) >= 2)
			board_traits.append(offer.traits)
			sites[site] = sites.get(site, 0) + 1
			families[offer.family] = families.get(offer.family, 0) + 1
			starter += int(Contracts.equipment_requirement(offer, Truck.STARTER).is_empty())
			reserve = reserve or offer.get("reserve", false)
			if preview.is_empty() or not Contracts.equipment_requirement(offer, preview.truck).is_empty() \
					or not _workable(offer, preview.truck):
				invalid += 1
				if invalid <= 5:
					print("Invalid offer ", offer.family, " on day ", day, " seed ", seed_value)
				continue
			if specialist_families.has(offer.family):
				var profile: int = specialist_families[offer.family]
				if Contracts.equipment_requirement(offer, profile) != "":
					invalid += 1
				board_profiles[profile] = true
				if not quotes.has(profile):
					quotes[profile] = [0, 0, 0]
				var owned_quote := Economy.equipment_quote(offer, profile, false)
				var rental_quote := Economy.equipment_quote(offer, profile, true)
				quotes[profile][0] += 1
				quotes[profile][1] += owned_quote.net
				quotes[profile][2] += rental_quote.net
			var total: int = offer.pickups.size()
			var written_off: int = Economy.settlement(offer, preview, 0, 0, 0, total * offer.loss).net
			worst_writeoff[offer.family] = mini(worst_writeoff.get(offer.family, written_off), written_off)
			var minutes := Economy.estimated_seconds(offer) / 60.0
			var share: float = offer.target / offer.deadline
			target_share = [minf(target_share[0], share), maxf(target_share[1], share)]
			if not Economy.graded(offer) or offer.target >= offer.deadline:
				late_targets += 1
			var rate: float = preview.net / minutes
			if not family_minutes.has(offer.family):
				family_minutes[offer.family] = [0, 0.0]
			family_minutes[offer.family][0] += 1
			family_minutes[offer.family][1] += rate
			shortest[offer.family] = mini(shortest.get(offer.family, preview.net), preview.net)
			longest[offer.family] = maxi(longest.get(offer.family, preview.net), preview.net)
			if quote.is_empty():
				continue
			bookable += 1
			if strategy == "starter" and (quote.truck != Truck.STARTER or quote.rental > 0):
				continue
			var score := float(quote.net)
			if strategy != "highest_net":
				var owned_bonus := 240.0 if quote.rental == 0 else 0.0
				score = (score + owned_bonus) / minutes - float(visits.get(site, 0)) * 3.0
			if score > best:
				best = score
				selected = id
		recent.append_array(board_traits)
		recent = recent.slice(maxi(0, recent.size() - Board.RECENT))
		for profile: int in board_profiles:
			var row: Dictionary = supply.get(profile, {"owned_days": 0, "rental_days": 0, "owned_offers": 0, "rental_offers": 0, "jobs": 0})
			row["owned_offers" if game.owns(profile) else "rental_offers"] += 1
			supply[profile] = row
		for profile: int in Economy.STOCK:
			if profile == Truck.STARTER:
				continue
			if not supply.has(profile):
				supply[profile] = {"owned_days": 0, "rental_days": 0, "owned_offers": 0, "rental_offers": 0, "jobs": 0}
		for profile: int in supply:
			if day >= Economy.dealer_day(profile):
				supply[profile]["owned_days" if game.owns(profile) else "rental_days"] += 1
		thin_days += int(bookable < 3)
		thin_starter_days += int(starter < 3 and strategy == "starter")
		short_boards += int(game.offers().size() < Board.SIZE)
		reserve_days += int(reserve)
		if selected.is_empty():
			dead_days += 1
			if game.pass_day() != OK:
				break
			continue
		var offer := game.contract_for(selected)
		var site := Board.site_of(offer)
		visits[site] = visits.get(site, 0) + 1
		if day <= 7:
			first_week[site] = true
		var count: int = offer.pickups.size()
		var lost := 0
		if strategy == "losses":
			lost = count if day in [1, 2, 5] or day % 13 == 0 else (1 if day % 5 == 0 else 0)
			damaged += int(lost > 0)
		var quote := game.quote(selected)
		var grade := _grade(strategy, day, lost)
		var bonus: int = offer.grade_bonus[grade]
		_count_stars(strategy, grade)
		var charges: int = offer.loss * lost
		# Holt's pace is set from the target time, so a three-star run wins a two-crew shift.
		var crew_bonus: int = offer.get("crew_bonus", 0) if offer.get("two_crew", false) and grade == 3 else 0
		var expected := Economy.settlement(offer, quote, count - lost, bonus, 0, charges, crew_bonus)
		var cash := game.cash()
		if game.accept(selected, true) != OK or game.cash() != cash - quote.rental \
				or game.settle(selected, day, {"delivered": count - lost, "total": count, "charges": charges,
				"bonus": bonus, "reason": "Clocked out", "losses": [], "stars": grade, "crew_bonus": crew_bonus,
				"wear": WEAR[strategy] + (DAMAGE_WEAR if lost > 0 else 0)}) != OK \
				or game.cash() != cash + expected.net or game.acknowledge_invoice() != OK:
			invalid += 1
			break
		if supply.has(quote.truck):
			supply[quote.truck].jobs += 1
		for profile: int in game._state.get("fleet", [Truck.STARTER]):
			if game.condition(profile) < Economy.WEAR_FLOOR:
				var fee := game.service_price(profile)
				if game.service(profile) == OK:
					services += 1
					service_cost += fee
		minimum_cash = mini(minimum_cash, game.cash())
		for profile: int in purchases:
			if profile in purchase_days:
				continue
			var result: Error
			if profile == Truck.COMPACT:
				result = game.buy_compact(strategy != "keep_mini")
			else:
				result = game._buy_expansion_truck(profile)
			if result == OK:
				purchase_days[profile] = day
			break
	var rows: Dictionary = stats.get(strategy, {"purchases": {}, "min_cash": 0, "visits": {}, "damage": 0, "first_week_sites": [],
		"services": 0, "service_cost": 0})
	rows.min_cash = mini(rows.min_cash, minimum_cash)
	rows.services += services
	rows.service_cost += service_cost
	rows.damage += damaged
	rows.first_week_sites.append(first_week.size())
	for profile: int in purchase_days:
		if not rows.purchases.has(profile):
			rows.purchases[profile] = []
		rows.purchases[profile].append(purchase_days[profile])
	for site: String in visits:
		rows.visits[site] = rows.visits.get(site, 0) + visits[site]
	stats[strategy] = rows


func _workable(offer: Dictionary, profile: int) -> bool:
	if not Board._clear_positions(offer):
		return false
	var site: String = offer.get("venue", "")
	if site.is_empty():
		if offer.family in ["shed_resort", "outbound_resort"]:
			for at: Vector3 in offer.pickups:
				if Vector2(at.x - offer.start.x, at.z - offer.start.z).length() < 1.25:
					return false
		return true
	var start: Vector3 = offer.start
	if not Venues.contains_freight(site, start):
		return false
	var blocks := Venues.obstacles(site)
	var size: Vector2 = {
		"bundle": Vector2(2.55, Pallet.SIZE.z), "casting": Vector2(3.40, 1.20),
		"coil": Pallet.INDUSTRIAL_DECK, "machine_skid": Pallet.INDUSTRIAL_DECK,
		"container": Vector2(Pallet.CONTAINER_SIZE.x, Pallet.CONTAINER_SIZE.z),
	}.get(offer.get("cargo_kind", ""), Vector2(Pallet.SIZE.x, Pallet.SIZE.z))
	for section: Array in [offer.pickups, offer.drops]:
		for at: Vector3 in section:
			if not Venues.contains_freight(site, at):
				return false
			if offer.get("venue_shelves", false) and at.y > 0.0:
				continue
			var pad := Rect2(Vector2(at.x - Venues.SITES[site].x, at.z) - size * 0.5, size)
			for block: Rect2 in blocks:
				if block.intersects(pad):
					return false
	if offer.family == "freight_transfer" and profile not in [Truck.STARTER, Truck.COMPACT, Truck.STAND_UP]:
		return false
	return true


func _check_reserve() -> void:
	var seen := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 46
	# Exhaust the receiving family to exercise the wider opening-job pool.
	for index: int in 4000:
		var offer := Board._candidate("morning_receiving", 1, rng)
		seen[Board.signature(offer)] = true
	var board := Board.generate(1, 174, [Truck.STARTER], false, seen, [])
	if board.size() != Board.SIZE or not board.values().any(func(offer: Dictionary) -> bool: return offer.get("reserve", false)):
		push_error("A spent receiving pool should use a new reserve layout.")
		invalid += 1


func _check_trailer() -> void:
	var game := SimCareer.new(314)
	game._state.day = 25
	game._state.cash = 150000
	game._buy_expansion_truck(Truck.ROUGH_HEAVY)
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var offer := Board._candidate("freight_transfer", game.day(), rng)
	Economy.price_offer(offer)
	offer.signature = Board.signature(offer)
	offer.id = "shift_" + offer.signature
	game._state.board = {offer.id: offer}
	game._state.offers = [offer.id]
	game._state.seen_jobs[offer.signature] = true
	var quote := game.quote(offer.id)
	if quote.is_empty() or quote.truck != Truck.STARTER or not game.can_book(offer.id):
		push_error("The inbound trailer should quote a truck that fits.")
		invalid += 1

	# Reopen a 0.13 booking and keep its terms until it is invoiced.
	offer.erase("low_mast")
	offer.callout = 160
	offer.rate = 200
	offer.transport = 0
	game.accept(offer.id, true)
	var saved_quote := game.quote(offer.id)
	var path := "user://balance-legacy-%d.cfg" % Time.get_ticks_usec()
	var save := ConfigFile.new()
	save.set_value("career", "state", game._state)
	if save.save(path) != OK:
		invalid += 1
		return
	var reopened := Career.new(path)
	if reopened.error != OK or saved_quote.truck != Truck.ROUGH_HEAVY or reopened.quote(offer.id) != saved_quote:
		push_error("An active 0.13 trailer booking must reopen on its original truck and quote.")
		invalid += 1
	else:
		var count: int = offer.pickups.size()
		var result := reopened.settle(offer.id, reopened.day(), {"delivered": count, "total": count, "charges": 0,
			"bonus": 0, "reason": "Clocked out", "losses": []})
		if result != OK or reopened.pending_invoice().net != saved_quote.net or reopened.acknowledge_invoice() != OK:
			push_error("An active 0.13 trailer booking must settle at its original quote.")
			invalid += 1
	DirAccess.remove_absolute(path)


func _check_fleet_rotation() -> void:
	var fleet := [Truck.STARTER, Truck.COMPACT, Truck.REACH, Truck.STAND_UP, Truck.ROUGH_NIMBLE,
		Truck.INDUSTRIAL, Truck.HANDLER]
	var seen := {}
	var recent := []
	var profiles := {}
	var handler_days := 0
	for day: int in range(31, 49):
		var board := Board.generate(day, 339, fleet, false, seen, recent, Truck.HANDLER)
		var specialist: Dictionary = board.values()[3]
		var profile: int = specialist_families.get(specialist.family, -1)
		profiles[profile] = true
		handler_days += int(profile == Truck.HANDLER)
	if profiles.size() != fleet.size() - 1 or handler_days != 13:
		push_error("A six-truck specialist fleet should rotate through every owned profile while favouring the equipped truck.")
		invalid += 1


func _payback() -> Dictionary:
	var result := {}
	for profile: int in supply:
		var row: Dictionary = supply[profile]
		var bookings := ceili(float(Economy.price(profile)) / Economy.STOCK[profile][2])
		var owned_rate: float = float(row.owned_offers) / maxi(1, row.owned_days)
		result[profile] = {"bookings": bookings,
			"owned_offer_days": owned_rate,
			"rental_offer_days": float(row.rental_offers) / maxi(1, row.rental_days),
			"working_days": ceili(bookings / owned_rate) if owned_rate > 0 else 0}
	return result


# Simulated grades: the high-net player works fast and clean for three stars. Careful players
# take two stars and beat the target one shift in four. Lost stock earns nothing.
func _grade(strategy: String, day: int, lost: int) -> int:
	if lost > 0:
		return 0
	if strategy == "highest_net" or day % 4 == 0:
		return 3
	return 2


func _count_stars(strategy: String, grade: int) -> void:
	if not stars.has(strategy):
		stars[strategy] = [0, 0, 0, 0]
	stars[strategy][grade] += 1


func _specialist_families() -> Dictionary:
	var result := {}
	for entry: Array in Board.SPECIALISTS:
		result[entry[0]] = entry[2]
	return result
