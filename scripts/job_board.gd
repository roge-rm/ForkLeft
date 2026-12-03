extends RefCounted

const Contracts := preload("res://scripts/contracts.gd")
const Pallet := preload("res://scripts/pallet.gd")
const Venues := preload("res://scripts/venue_catalogue.gd")
const Truck := preload("res://scripts/truck.gd")
const Clients := preload("res://scripts/clients.gd")
const Holt := preload("res://scripts/holt.gd")
const LaneGraph := preload("res://scripts/lane_graph.gd")

const VERSION := 1
const SIZE := 5
const RECENT := 20
# New offers on the first days get this much more time, rounded to the nearest half minute.
const EASY_DAYS := 3
const EASY_DEADLINE := 1.2
const SAMPLES := 320
const NOVELTY_SAMPLES := 48
const CEDAR := "cedar"
const JUNIPER := "juniper"
const ALDER := "alder"
const WILLOW := "willow"

# Shift events. About one shift in three gets one, rolled from its own stream so boards
# without events stay as they were. "pays" is true when the event can add pay, and the card says so.
# A new type needs a row here and a case in _event_for that returns {} where it can't apply.
const EVENT_CHANCE := 0.38
const EVENTS := [
	{"id": "rush", "weight": 3, "pays": true},
	{"id": "fragile", "weight": 2, "pays": false},
	{"id": "blocked", "weight": 2, "pays": false},
	{"id": "misplaced", "weight": 2, "pays": false},
	{"id": "safety", "weight": 2, "pays": true},
]
const RUSH_FAMILIES := ["morning_receiving", "floor_returns", "packing_transfer", "dock_staging",
	"outbound_resort", "yard_outbound", "gate_collection", "yard_sort", "shed_resort"]
const FRAGILE_DAMAGE_SPEED := 1.7
# Conditions, rolled from their own stream so boards and events stay as they were. Night comes
# from NIGHT_DAY at any site, rain from RAIN_DAY at the outdoor sites. Both can fall on one shift.
const DAY := "day"
const NIGHT := "night"
const RAIN := "rain"
const NIGHT_RAIN := "night rain"
const CONDITIONS := [DAY, NIGHT, RAIN, NIGHT_RAIN]
const NIGHT_DAY := 8
const NIGHT_CHANCE := 0.2
const RAIN_DAY := 10
const RAIN_CHANCE := 0.2
const RAIN_SITES := [JUNIPER, WILLOW, Venues.GRANITE, Venues.PORT_MASON]
const FRAGILE_BLOCKED := ["container", "glass"]
# Blocked aisle: Cedar floor work that crosses the rack block, so another aisle stays open.
const BLOCKED_FAMILIES := ["morning_receiving", "floor_returns", "packing_transfer", "dock_staging",
	"cedar_route", "shelf_top_up", "shelf_rotation", "glass_stock"]
# Misplaced pallet: the load waits in a free floor spot this far from its marked one, in metres.
const MISPLACED_RANGE := Vector2(2.0, 9.0)
# Safety walk: a loop of Cedar's lanes up two aisles and along the cross aisles at these z, or
# back and forth along the south cross aisle, kept this far from every pickup, drop and stand.
# Start and length are in seconds of shift.
const SAFETY_LANES := Vector2(1.9, -11.25)
const SAFETY_CLEAR := 1.3
const SAFETY_AISLE_X := {"west": -6.6, "centre": 0.0, "east": 6.6}
const SAFETY_START := Vector2(20.0, 45.0)
const SAFETY_LENGTH := Vector2(120.0, 180.0)

# Floor positions are grouped by work area. The first row is Cedar's inbound door.
const CEDAR_NORTH := [
	Vector3(-1.48, 0, -12.65), Vector3(0, 0, -12.65), Vector3(1.48, 0, -12.65),
	Vector3(-6.60, 0, -6.60), Vector3(-6.60, 0, -3.30),
	Vector3(6.65, 0, -6.20), Vector3(6.65, 0, -2.20), Vector3(0, 0, -4.10),
]
const CEDAR_SOUTH := [
	Vector3(-6.60, 0, 3.65), Vector3(-6.60, 0, 7.05), Vector3(-2.65, 0, 8.65),
	Vector3(0.20, 0, 8.55), Vector3(6.65, 0, 7.45), Vector3(6.65, 0, 3.55),
]
const JUNIPER_NORTH := [
	Vector3(27, 0, -5.30), Vector3(30, 0, -6.30), Vector3(33.40, 0, -5.30),
	Vector3(26.60, 0, -8.10), Vector3(30, 0, -9.00), Vector3(33.40, 0, -8.10),
]
const JUNIPER_SOUTH := [
	Vector3(27, 0, 4.45), Vector3(30, 0, 4.00), Vector3(33.40, 0, 4.45),
	Vector3(27, 0, 7.65), Vector3(30, 0, 7.60), Vector3(33.40, 0, 7.25),
]
const ALDER_STAGING := [
	Vector3(55.60, 0, 5.75), Vector3(60.40, 0, 5.75),
	Vector3(55.60, 0, 7.85), Vector3(60.40, 0, 7.85), Vector3(58.0, 0, 6.75),
]
const OPENING_VENUES := [
	["produce_sort", "empty_crates"], ["split_orders", "long_bundles"],
	["cooler_exchange"], ["freight_transfer"],
]
const LATE_OPENINGS := {
	Contracts.MERIDIAN_DAY: ["glass_thresholds", "bottling_returns"],
	Contracts.PORT_SKIDS_DAY: ["rail_shed_skids"],
}
const SPECIALISTS := [
	["line_changeover", 3, Truck.COMPACT],
	["heavy_outbound", Contracts.EXPANSION_DAY, Truck.COUNTERBALANCE],
	["transfer_stands", Contracts.EXPANSION_DAY, Truck.COUNTERBALANCE],
	["heavy_restock", Contracts.EXPANSION_DAY, Truck.COUNTERBALANCE],
	["high_bay_clearance", Contracts.REACH_DAY, Truck.REACH],
	["wet_apron_transfer", Contracts.PNEUMATIC_DAY, Truck.PNEUMATIC],
	["timber_sort", Contracts.TIMBER_NIMBLE_DAY, Truck.ROUGH_NIMBLE],
	["timber_haul", Contracts.TIMBER_HEAVY_DAY, Truck.ROUGH_HEAVY],
	["trailer_loading", Contracts.STAND_UP_DAY, Truck.STAND_UP],
	["freezer_reserve", Contracts.REACH_DAY, Truck.REACH],
	["outbound_manifest", Contracts.STAND_UP_DAY, Truck.STAND_UP],
	["precast_sort", Contracts.GRANITE_DAY, Truck.ROUGH_NIMBLE],
	["crane_sequence", Contracts.GRANITE_DAY + 1, Truck.ROUGH_HEAVY],
	["coil_cradles", Contracts.INDUSTRIAL_DAY, Truck.INDUSTRIAL],
	["machine_clearance", Contracts.INDUSTRIAL_DAY + 1, Truck.INDUSTRIAL],
	["heavy_castings", Contracts.INDUSTRIAL_DAY + 2, Truck.INDUSTRIAL],
	["empty_inspection", Contracts.HANDLER_DAY, Truck.HANDLER],
	["empty_stack", Contracts.HANDLER_DAY + 1, Truck.HANDLER],
]


## Trusted gives Cedar's standing contract. Clients holds standing records by customer (see clients.gd).
static func generate(day: int, seed_value: int, fleet: Array, trusted: bool, seen: Dictionary,
		recent: Array, equipped := Truck.STARTER, clients := {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, day, VERSION])
	# Standing draws use their own stream so boards for clients at the default stay as they were.
	var picker := RandomNumberGenerator.new()
	picker.seed = hash([seed_value, day, "clients"])
	var cedar := ["morning_receiving", "floor_returns", "shelf_top_up", "shelf_rotation", "packing_transfer"]
	if day >= 3:
		cedar.append("dock_staging")
	if day >= Contracts.EXPANSION_DAY:
		cedar.append("glass_stock")
	if trusted:
		cedar.append("cedar_route")
	var juniper := ["yard_outbound", "gate_collection", "yard_sort"]
	if day >= 7:
		cedar.append("outbound_resort")
		juniper.append("shed_resort")
	var light := cedar + juniper
	var venue_pool := []
	if day >= 2:
		venue_pool.append_array(OPENING_VENUES[0])
	if day >= 3:
		venue_pool.append_array(OPENING_VENUES[1])
	if day >= 7:
		venue_pool.append_array(OPENING_VENUES[2])
	if day >= 8:
		venue_pool.append_array(OPENING_VENUES[3])
	for opening_day: int in LATE_OPENINGS:
		if day >= opening_day:
			venue_pool.append_array(LATE_OPENINGS[opening_day])
	light.append_array(venue_pool)
	var spotlight := []
	var owned := {}
	var opening := []
	for entry: Array in SPECIALISTS:
		if day >= entry[1]:
			if entry[2] in fleet:
				if not owned.has(entry[2]):
					owned[entry[2]] = []
				owned[entry[2]].append(entry[0])
			else:
				spotlight.append(entry[0])
			if day == entry[1]:
				opening.append(entry[0])

	var owned_profiles := owned.keys()
	var regular := _regular_client(day, trusted, clients)
	var regular_pool := []
	# Light regular work takes the first slot. A client with only specialist work takes the fourth,
	# so the board keeps its three Mini jobs without pushing out other specialist offers.
	var regular_index := 0
	if not regular.is_empty() and regular != Contracts.CEDAR_ROUTE.customer:
		var is_regular := func(family: String) -> bool: return client_of(family) == regular
		regular_pool = light.filter(is_regular)
		if regular_pool.is_empty():
			regular_index = 3
			for families: Array in owned.values():
				regular_pool.append_array(families.filter(is_regular))
		if regular_pool.is_empty():
			regular_pool = spotlight.filter(is_regular)
	var first_regular := regular == Contracts.CEDAR_ROUTE.customer or (regular_index == 0 and not regular_pool.is_empty())
	var board := {}
	var board_traits: Array = []
	var quote_slot := Holt.quote_slot(seed_value, day, SIZE)
	var starter_choices := 0
	for slot: int in SIZE:
		var pool := light
		if slot == 0 and regular == Contracts.CEDAR_ROUTE.customer:
			pool = ["cedar_route"]
		elif slot == regular_index and not regular_pool.is_empty() \
				and not (slot == 3 and day in [Contracts.REACH_DAY, Contracts.STAND_UP_DAY]):
			pool = regular_pool
		elif slot == 0:
			pool = ["morning_receiving"] if day == 1 else [
				"morning_receiving", "floor_returns", "shelf_top_up", "packing_transfer"]
		elif slot == 1:
			pool = juniper if day < 7 or day % 3 == 0 else juniper + venue_pool
		elif slot == 2 and day >= 2:
			if day < 7:
				pool = OPENING_VENUES[0] if day % 2 == 0 else OPENING_VENUES[1]
			elif LATE_OPENINGS.has(day):
				pool = LATE_OPENINGS[day]
			elif day == 7 or day == 8:
				pool = OPENING_VENUES[day - 5]
			else:
				pool = venue_pool
		elif slot == 3:
			if day == Contracts.REACH_DAY:
				pool = ["freezer_reserve"]
			elif day == Contracts.STAND_UP_DAY:
				pool = ["outbound_manifest"]
			elif not owned.is_empty():
				var rotation := day / 3 if owned.has(equipped) else day
				var profile: int = owned_profiles[posmod(rotation + seed_value, owned_profiles.size())]
				pool = owned[equipped if day % 3 != 0 and owned.has(equipped) else profile]
		elif slot == 4:
			if not opening.is_empty():
				pool = [opening[0]]
			elif not spotlight.is_empty():
				pool = [spotlight[posmod(day + seed_value, spotlight.size())]]
			elif not owned.is_empty():
				pool = owned[owned_profiles[posmod(day + seed_value + 1, owned_profiles.size())]]
		var needs_starter := starter_choices + SIZE - slot <= 3
		if needs_starter:
			pool = light
		var offer := _pick(pool, day, rng, seen, recent, board_traits)
		if pool != light and offer.is_empty():
			offer = _pick(light, day, rng, seen, recent, board_traits)
			if not offer.is_empty() and slot < 3:
				offer.reserve = true
		elif not offer.is_empty() and slot == 0 and day > 1 and not first_regular and _novelty(offer.traits, recent, board_traits) < 2:
			var alternate := _pick(cedar, day, rng, seen, recent, board_traits)
			if not alternate.is_empty() and _novelty(alternate.traits, recent, board_traits) \
					> _novelty(offer.traits, recent, board_traits):
				offer = alternate
		var regular_slot: bool = slot == regular_index and pool == regular_pool and not offer.is_empty() \
			and offer.customer == regular
		if not offer.is_empty() and not regular_slot and Clients.quiet(clients, offer.customer, day) \
				and picker.randf() < 0.5:
			var others := light.filter(func(family: String) -> bool:
				return not Clients.quiet(clients, client_of(family), day))
			var other := {} if others.is_empty() else _pick(others, day, rng, seen, recent, board_traits)
			if not other.is_empty():
				offer = other
		if offer.is_empty():
			continue
		if regular_slot:
			offer.regular = true
			offer.priority = true
		elif not offer.get("standing", false) and Clients.standing(clients, offer.customer) >= Clients.PRIORITY \
				and picker.randf() < Clients.PRIORITY_CHANCE:
			offer.priority = true
		if slot >= 3 and needs_starter:
			offer.reserve = true
		# Holt draws use their own stream so boards without Holt work stay as they were.
		var holt := Holt.rng(seed_value, day, slot)
		if day >= Holt.CREW_DAY and Holt.can_crew(offer, site_of(offer)) and holt.randf() < Holt.CREW_CHANCE:
			var crew := Holt.crew_offer(offer, site_of(offer), holt)
			crew.signature = signature(crew)
			if _clear_positions(crew) and not seen.has(crew.signature):
				crew.traits = _traits(crew)
				offer = crew
		elif slot == quote_slot and not offer.get("regular", false) and not offer.get("standing", false):
			offer.holt_quote = true
		var event := _roll_event(offer, seed_value, day, slot)
		if not event.is_empty():
			offer.event = event
		var condition := roll_condition(offer, seed_value, day, slot)
		if condition != DAY:
			offer.condition = condition
		if Contracts.equipment_requirement(offer, Truck.STARTER).is_empty():
			starter_choices += 1
		offer.id = "shift_" + offer.signature
		board[offer.id] = offer
		seen[offer.signature] = true
		board_traits.append(offer.traits)
	recent.append_array(board_traits)
	while recent.size() > RECENT:
		recent.pop_front()
	return board


static func _roll_event(offer: Dictionary, seed_value: int, day: int, slot: int) -> Dictionary:
	var picker := RandomNumberGenerator.new()
	picker.seed = hash([seed_value, day, slot, "event"])
	var chance := picker.randf()
	var pick := picker.randf()
	var detail := RandomNumberGenerator.new()
	detail.seed = hash([seed_value, day, slot, "event detail"])
	if chance >= EVENT_CHANCE or offer.get("two_crew", false):
		return {}
	var open := []
	for entry: Dictionary in EVENTS:
		var event := _event_for(entry.id, offer, detail)
		if not event.is_empty():
			open.append([entry, event])
	var total := 0
	for choice: Array in open:
		total += int(choice[0].weight)
	var at := pick * total
	for choice: Array in open:
		at -= int(choice[0].weight)
		if at < 0.0:
			return choice[1]
	return {}


## The event of this type for the offer, or {} where it can't apply.
static func _event_for(id: String, offer: Dictionary, picker: RandomNumberGenerator) -> Dictionary:
	match id:
		"rush":
			return _rush_event(offer, picker)
		"fragile":
			if offer.has("damage_speed") or offer.get("steel", false) or offer.get("shop", false) \
					or offer.get("timber", false) or offer.get("cargo_kind", "") in FRAGILE_BLOCKED \
					or offer.get("cargo_kind", "") in Pallet.INDUSTRIAL:
				return {}
			return {"id": id, "load": picker.randi_range(0, offer.pickups.size() - 1)}
		"blocked":
			return _blocked_event(offer, picker)
		"misplaced":
			return _misplaced_event(offer, picker)
		"safety":
			return _safety_event(offer, picker)
	return {}


## An inspector walks a loop up two open Cedar aisles, or back and forth along the south cross
## aisle where fewer aisles are free. Only where the walk stays clear of the shift's pickups, drops,
## stands and closure.
static func _safety_event(offer: Dictionary, picker: RandomNumberGenerator) -> Dictionary:
	if site_of(offer) != CEDAR or offer.get("high_bay", false) or offer.get("dock_check_in", false):
		return {}
	var first := picker.randi_range(0, 2)
	var second := picker.randi_range(1, 2)
	var reverse := picker.randi_range(0, 1) == 1
	var start := snappedf(lerpf(SAFETY_START.x, SAFETY_START.y, picker.randf()), 0.5)
	var length := snappedf(lerpf(SAFETY_LENGTH.x, SAFETY_LENGTH.y, picker.randf()), 5.0)
	var open := []
	for aisle: String in LaneGraph.CEDAR_AISLES:
		if offer.has("closure") and LaneGraph.aisle_of(Vector3(offer.closure.x, 0, -5.0)) == aisle:
			continue
		var x: float = SAFETY_AISLE_X[aisle]
		var lane := [Vector3(x, 0, SAFETY_LANES.x), Vector3(x, 0, SAFETY_LANES.y)]
		if _lane_clear(offer, lane):
			open.append(x)
	var route := []
	if open.size() >= 2:
		var a: float = open[first % open.size()]
		var b: float = open[(first + second) % open.size()]
		if a == b:
			b = open[(open.find(a) + 1) % open.size()]
		route = [Vector3(a, 0, SAFETY_LANES.x), Vector3(b, 0, SAFETY_LANES.x),
			Vector3(b, 0, SAFETY_LANES.y), Vector3(a, 0, SAFETY_LANES.y)]
		if not _lane_clear(offer, route.slice(0, 2)) or not _lane_clear(offer, route.slice(2, 4)):
			route = []
	if route.is_empty():
		for end: float in [6.6, 4.8]:
			var lane := [Vector3(-end, 0, SAFETY_LANES.x), Vector3(end, 0, SAFETY_LANES.x)]
			if _lane_clear(offer, lane):
				route = lane
				break
	if route.is_empty():
		return {}
	if reverse:
		route.reverse()
	return {"id": "safety", "route": route, "start": start, "length": length}


## True when the segment from lane[0] to lane[1] passes no pickup, drop or closure within SAFETY_CLEAR.
static func _lane_clear(offer: Dictionary, lane: Array) -> bool:
	var points: Array = offer.pickups + offer.drops
	if offer.has("closure"):
		points.append(offer.closure)
	var from := Vector2(lane[0].x, lane[0].z)
	var to := Vector2(lane[1].x, lane[1].z)
	return points.all(func(at: Vector3) -> bool:
		return Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), from, to).distance_to(
			Vector2(at.x, at.z)) >= SAFETY_CLEAR)


## One Cedar aisle closes partway through. Only aisles with no pickup or drop in them, and only
## where the lane graph still joins the start to every pickup and drop.
static func _blocked_event(offer: Dictionary, picker: RandomNumberGenerator) -> Dictionary:
	if offer.get("family", "") not in BLOCKED_FAMILIES or site_of(offer) != CEDAR \
			or offer.get("high_bay", false) or offer.get("dock_check_in", false):
		return {}
	var points: Array = offer.pickups + offer.drops
	if not points.any(func(at: Vector3) -> bool: return at.z < -0.5) \
			or not points.any(func(at: Vector3) -> bool: return at.z > -0.5):
		return {}
	var open := []
	for aisle: String in LaneGraph.CEDAR_AISLES:
		if offer.has("closure") and LaneGraph.aisle_of(Vector3(offer.closure.x, 0, -5.0)) == aisle:
			continue
		if points.any(func(at: Vector3) -> bool: return LaneGraph.aisle_of(at) == aisle):
			continue
		if LaneGraph.reachable(aisle, offer.get("start", Vector3(0, 0, 2.65)), points):
			open.append(aisle)
	if open.is_empty():
		return {}
	var aisle: String = open[picker.randi_range(0, open.size() - 1)]
	var z: float = LaneGraph.CLOSURE_Z[picker.randi_range(0, LaneGraph.CLOSURE_Z.size() - 1)]
	var kind := "truck" if picker.randi_range(0, 1) == 0 else "spill"
	var span: Vector2 = LaneGraph.CEDAR_AISLES[aisle]
	return {"id": "blocked", "aisle": aisle, "kind": kind, "at": Vector3((span.x + span.y) * 0.5, 0, z),
		"size": Vector2(span.y - span.x, LaneGraph.CLOSURE_DEPTH)}


## One floor pickup starts in a free floor spot nearby instead of its marked one.
static func _misplaced_event(offer: Dictionary, picker: RandomNumberGenerator) -> Dictionary:
	if site_of(offer) not in [CEDAR, JUNIPER] or offer.get("high_bay", false) or offer.get("dock_check_in", false) \
			or offer.get("rough_yard", false):
		return {}
	var count: int = offer.pickups.size()
	var first := picker.randi_range(0, count - 1)
	var choice := picker.randf()
	for step: int in count:
		var index := (first + step) % count
		var pickup: Vector3 = offer.pickups[index]
		if pickup.y != 0.0:
			continue
		var spots := _free_spots(offer, pickup)
		if not spots.is_empty():
			var at: Vector3 = spots[mini(int(choice * spots.size()), spots.size() - 1)]
			return {"id": "misplaced", "load": index, "at": at, "area": area_name(at)}
	return {}


## Floor spots from the site rows near the given pickup that nothing uses and that keep the bays clear.
static func _free_spots(offer: Dictionary, pickup: Vector3) -> Array:
	var taken: Array = offer.pickups + offer.drops
	var spots := []
	for at: Vector3 in CEDAR_NORTH + CEDAR_SOUTH + JUNIPER_NORTH + JUNIPER_SOUTH:
		var distance := Vector2(at.x, at.z).distance_to(Vector2(pickup.x, pickup.z))
		if at in taken or distance < MISPLACED_RANGE.x or distance > MISPLACED_RANGE.y \
				or (at.z < 0.0) != (pickup.z < 0.0):
			continue
		var test := offer.duplicate()
		test.pickups = offer.pickups + [at]
		if _clear_positions(test):
			spots.append(at)
	return spots


## A plain name for where a floor spot is, for Dispatch's radio messages.
static func area_name(at: Vector3) -> String:
	if absf(at.x - 30.0) < 10.0:
		var row := "north" if at.z < 0.0 else "south"
		var end := "west" if at.x < 29.0 else ("east" if at.x > 31.0 else "middle")
		return "the %s end of the %s rows" % [end, row]
	if at.z < -11.0:
		return "the inbound doors"
	if at.z < 0.0:
		var aisle := LaneGraph.aisle_of(at)
		return "the %s aisle" % aisle if not aisle.is_empty() else "the north side"
	return "the west outbound bays" if at.x < -4.0 else ("the east outbound bays" if at.x > 4.0 else "the middle outbound bays")


## The middle of the area area_name() names, for a sign over it: an aisle's middle, or the
## middle of the floor spots that share the name.
static func area_centre(at: Vector3) -> Vector3:
	var aisle := LaneGraph.aisle_of(at)
	if absf(at.x - 30.0) >= 10.0 and at.z >= -11.0 and at.z < 0.0 and not aisle.is_empty():
		var span: Vector2 = LaneGraph.CEDAR_AISLES[aisle]
		return Vector3((span.x + span.y) * 0.5, 0, (LaneGraph.RACK_Z.x + LaneGraph.RACK_Z.y) * 0.5)
	var name := area_name(at)
	var total := Vector3.ZERO
	var count := 0
	for spot: Vector3 in CEDAR_NORTH + CEDAR_SOUTH + JUNIPER_NORTH + JUNIPER_SOUTH:
		if area_name(spot) == name:
			total += spot
			count += 1
	return total / count if count > 0 else at * Vector3(1, 0, 1)


## An extra load on the same floor: a free pickup and bay from the rows the offer already uses.
static func _rush_event(offer: Dictionary, picker: RandomNumberGenerator) -> Dictionary:
	var count: int = offer.pickups.size()
	if offer.get("family", "") not in RUSH_FAMILIES or count < 2 or count >= 5:
		return {}
	if not (offer.pickups + offer.drops).all(func(at: Vector3) -> bool: return at.y == 0.0):
		return {}
	var pickups := _spare(offer.pickups, offer, true)
	if pickups.is_empty():
		return {}
	var pickup: Vector3 = pickups[picker.randi_range(0, pickups.size() - 1)]
	var test := offer.duplicate()
	test.pickups = offer.pickups + [pickup]
	var drops := _spare(offer.drops, test, false)
	if drops.is_empty():
		return {}
	var drop: Vector3 = drops[picker.randi_range(0, drops.size() - 1)]
	return {"id": "rush", "pickup": pickup, "drop": drop, "number": "%02d" % (count + 1)}


## Positions in the same row as the given ones that nothing else uses and that keep the bays clear.
static func _spare(used: Array, offer: Dictionary, pickups: bool) -> Array:
	var row := []
	for group: Array in [CEDAR_NORTH, CEDAR_SOUTH, JUNIPER_NORTH, JUNIPER_SOUTH]:
		if used[0] in group:
			row = group
	if row == CEDAR_NORTH and pickups:
		row = CEDAR_NORTH.slice(0, 3) if used[0] in CEDAR_NORTH.slice(0, 3) else CEDAR_NORTH.slice(3)
	var taken: Array = offer.pickups + offer.drops
	return row.filter(func(at: Vector3) -> bool:
		if at in taken:
			return false
		var test := offer.duplicate()
		if pickups:
			test.pickups = offer.pickups + [at]
		else:
			test.drops = offer.drops + [at]
		return _clear_positions(test))


static func event_of(offer: Dictionary) -> Dictionary:
	var event: Variant = offer.get("event", {})
	return event if event is Dictionary else {}


## True when the offer's event can add pay.
static func event_pays(offer: Dictionary) -> bool:
	var id: Variant = event_of(offer).get("id", "")
	for entry: Dictionary in EVENTS:
		if entry.id == id:
			return entry.pays
	return false


## The shift's condition for a board slot. Offers without one are day shifts.
static func roll_condition(offer: Dictionary, seed_value: int, day: int, slot: int) -> String:
	var picker := RandomNumberGenerator.new()
	picker.seed = hash([seed_value, day, slot, "condition"])
	var night := picker.randf() < NIGHT_CHANCE and day >= NIGHT_DAY
	var rain := picker.randf() < RAIN_CHANCE and day >= RAIN_DAY and site_of(offer) in RAIN_SITES
	if night and rain:
		return NIGHT_RAIN
	if night:
		return NIGHT
	return RAIN if rain else DAY


static func condition_of(offer: Dictionary) -> String:
	var condition: Variant = offer.get("condition", DAY)
	return condition if condition is String and condition in CONDITIONS else DAY


static func is_night(offer: Dictionary) -> bool:
	return condition_of(offer) in [NIGHT, NIGHT_RAIN]


static func is_rain(offer: Dictionary) -> bool:
	return condition_of(offer) in [RAIN, NIGHT_RAIN]


## The client with today's standing contract slot, or empty. Clients at standing 5 take turns.
static func _regular_client(day: int, trusted: bool, clients: Dictionary) -> String:
	var regulars := [Contracts.CEDAR_ROUTE.customer] if trusted else []
	var others := clients.keys().filter(func(customer: String) -> bool:
		return customer != Contracts.CEDAR_ROUTE.customer and Clients.standing(clients, customer) >= Clients.REGULAR)
	others.sort()
	regulars.append_array(others)
	return "" if regulars.is_empty() else regulars[day % regulars.size()]


static var _family_clients := {}


## The customer a job family belongs to.
static func client_of(family: String) -> String:
	if not _family_clients.has(family):
		var rng := RandomNumberGenerator.new()
		rng.seed = 1
		_family_clients[family] = str(_candidate(family, 30, rng).get("customer", ""))
	return _family_clients[family]


static func _pick(pool: Array, day: int, rng: RandomNumberGenerator, seen: Dictionary, recent: Array,
		board_traits: Array) -> Dictionary:
	var best := {}
	var best_score := -1
	var scores := {}
	for attempt: int in SAMPLES:
		if attempt >= NOVELTY_SAMPLES and not best.is_empty():
			break
		var offer := _candidate(pool[rng.randi_range(0, pool.size() - 1)], day, rng)
		if offer.is_empty() or not _clear_positions(offer):
			continue
		offer.traits = _traits(offer)
		if not scores.has(offer.traits):
			scores[offer.traits] = _novelty(offer.traits, recent, board_traits)
		var score: int = scores[offer.traits]
		if score <= best_score:
			continue
		offer.signature = signature(offer)
		if seen.has(offer.signature):
			continue
		if score >= 2:
			return offer
		if score > best_score:
			best_score = score
			best = offer
	return best


static func _candidate(family: String, day: int, rng: RandomNumberGenerator) -> Dictionary:
	var offer: Dictionary
	match family:
		"outbound_resort", "shed_resort":
			var yard := family == "shed_resort"
			var row := JUNIPER_SOUTH if yard else CEDAR_SOUTH
			var first := rng.randi_range(0, 1) * 3
			offer = _floor(Contracts.YARD if yard else Contracts.RETURNS, row.slice(first, first + 3),
				row.slice(3 - first, 6 - first), "Shed Lane Shuffle" if yard else "Outbound Re-sort",
				"Re-sort the loads at the shed without crossing the shuttle road." if yard
				else "Move the loads between outbound bays. Leave the inbound aisles clear.", 2, 3, rng)
		"yard_sort":
			offer = _floor(Contracts.YARD, JUNIPER_NORTH.slice(0, 3), JUNIPER_NORTH.slice(3),
				"Gate-side Sort", "Keep the gate approach clear as you move freight between the north rows.", 2, 3, rng)
			if rng.randi_range(0, 1) == 1:
				var sorted: Array = offer.pickups
				offer.pickups = offer.drops
				offer.drops = sorted
		"yard_outbound", "gate_collection":
			var back := family == "gate_collection"
			offer = _floor(Contracts.BOOK[family], JUNIPER_SOUTH if back else JUNIPER_NORTH,
				JUNIPER_NORTH if back else JUNIPER_SOUTH,
				"Gate Collection" if back else "Shed Staging",
				"Bring freight north for collection. Give the shuttle room at the crossing." if back
				else "Take freight south to the shed. Check for the yard shuttle before crossing.", 2, 4, rng)
		"dock_staging":
			offer = _floor(Contracts.DOCK, CEDAR_NORTH.slice(3), CEDAR_SOUTH,
				"Dock Staging", "Stage the outbound dry goods at the doors. The east aisle is narrow at the barrier.",
				2, 4, rng)
		"packing_transfer":
			offer = _floor(Contracts.RETURNS, CEDAR_SOUTH, CEDAR_NORTH, "Packing Returns",
				"Bring the packing returns back to the north side. Keep the centre aisle clear.", 2, 4, rng)
		"morning_receiving", "cedar_route", "floor_returns":
			var base: Dictionary = Contracts.BOOK[family]
			var sources := CEDAR_NORTH
			if family == "morning_receiving":
				sources = CEDAR_NORTH.slice(0, 3)
			elif family == "floor_returns":
				sources = CEDAR_NORTH.slice(3)
			offer = _floor(base, sources, CEDAR_SOUTH, base.name,
				"Move the marked floor stock south to its assigned staging bays.", 2, 4, rng)
			if family != "morning_receiving" and rng.randi_range(0, 2) == 0:
				offer.closure = Vector3(6.60 if rng.randi_range(0, 1) else -6.60, 0, 0.75)
				offer.brief += " A barrier narrows the %s aisle." % ("east" if offer.closure.x > 0 else "west")
			offer.standing = family == "cedar_route"
		"shelf_top_up", "shelf_rotation", "glass_stock":
			var base: Dictionary = Contracts.BOOK[family]
			var take_down := family == "shelf_rotation"
			offer = _floor(base, CEDAR_NORTH.slice(3), CEDAR_SOUTH, base.name,
				"Lower the stock off its stands and take it to the floor bays." if take_down
				else "Bring floor stock to the raised stands.", 2, 3, rng)
			var raised: Array = offer.pickups if take_down else offer.drops
			for index: int in raised.size():
				var at: Vector3 = raised[index]
				at.y = 0.90 if (index == 0 or family == "glass_stock") else [0.0, 0.48, 0.90][rng.randi_range(0, 2)]
				raised[index] = at
			if family == "glass_stock":
				offer.brief += " Keep the glass steady over turns and during set-down."
		"line_changeover":
			var resupply := rng.randi_range(0, 1) == 0
			offer = _floor(Contracts.MACHINE_SHOP, ALDER_STAGING if resupply else Contracts.MACHINE_SHOP.pickups,
				Contracts.MACHINE_SHOP.pickups if resupply else ALDER_STAGING, "Press Replenishment" if resupply
				else "Line Changeover", "Fit the offset fork pockets and place the stillages on the press stands." if resupply
				else "Pull the offset stillages from the press stands to the shop staging area.", 1, 2, rng)
			offer.start = Vector3(58, 0.407, 2.5)
		"heavy_outbound":
			offer = _floor(Contracts.HEAVY_OUTBOUND, JUNIPER_NORTH, JUNIPER_SOUTH, "Steel Outbound",
				"Keep the steel stillages low through the yard shuttle crossing.", 2, 3, rng)
		"transfer_stands", "heavy_restock", "high_bay_clearance", "wet_apron_transfer", "timber_sort", "timber_haul", "trailer_loading":
			offer = _specialist(family, rng)
		_:
			offer = _venue_job(family, rng)
			if offer.is_empty():
				return {}
	if offer.get("yard", false) and not offer.get("rough_yard", false):
		offer.start = Vector3(30, 0.407, -3.65) if family in ["yard_sort", "gate_collection"] else Vector3(30, 0.407, 3.20)
		offer.heading = PI if family in ["gate_collection", "shed_resort"] else 0.0
		if family == "shed_resort":
			offer.start = Vector3(31.70, 0.407, 3.80)
	elif site_of(offer) == CEDAR and not offer.get("high_bay", false) and not offer.get("dock_check_in", false):
		offer.start = Vector3(0, 0.407, 2.65)
		offer.heading = PI if family in ["packing_transfer", "outbound_resort"] else 0.0
	if day <= 2 and offer.get("yard", false):
		offer.deadline = maxf(offer.deadline, 600.0)
	if day <= EASY_DAYS:
		offer.deadline = roundf(offer.deadline * EASY_DEADLINE / 30.0) * 30.0
	offer.family = family
	return offer


static func _venue_job(family: String, rng: RandomNumberGenerator) -> Dictionary:
	var base := {"deadline": 720.0, "mass": 420.0, "rate": 0, "bonus_rate": 0, "bonus_cap": 0, "loss": 0}
	var site: String
	var title: String
	var brief: String
	var sources: Array
	var destinations: Array
	var minimum := 2
	var maximum := 4
	match family:
		"produce_sort", "empty_crates":
			site = Venues.PINE
			var empties := family == "empty_crates"
			title = "Crate Returns" if empties else "Cooler Door Sort"
			brief = "Clear the empty crates to the van lanes across the pedestrian crossing." if empties \
				else "Sort the produce by cooler door. Watch for staff at the marked crossing."
			base.freight = "Empty crates" if empties else "Mixed produce"
			base.mass = 180.0 if empties else 420.0
			base.cargo_kind = "crates" if empties else "produce"
			base.cargo_colour = Color("576e58") if empties else Color("788058")
			base.bay_half = Vector2(1.04, 0.88)
			sources = _row([-7.5, -5.4, -2.5, 0.0, 2.5, 5.4, 7.5], 9.7)
			destinations = _row([-7.2, -4.8, -1.2, 1.2, 4.8, 7.2], -12.2)
			if empties:
				var van_row := sources
				sources = destinations
				destinations = van_row
		"split_orders", "long_bundles":
			site = Venues.RIVERBEND
			var bundles := family == "long_bundles"
			title = "Long Timber Staging" if bundles else "Customer Order Split"
			brief = "Carry the long timber packs low. Both ends must clear the canopy posts and the parked flatbed." if bundles \
				else "Split the bagged orders between the marked pickup stalls along the drive-through."
			base.freight = "Long timber packs" if bundles else "Bagged materials"
			base.cargo_kind = "bundle" if bundles else "bags"
			base.mass = 565.0 if bundles else 485.0
			base.deadline = 840.0 if bundles else 720.0
			sources = _row([-2.1, 2.1], -11.8) + _row([-7.15], -10.0) + _row([-2.1, 2.1], -8.6)
			destinations = _row([-7.25, -2.1, 2.1, 7.05], 9.0) + _row([-2.1, 2.1], 12.4)
			if bundles:
				base.bay_half = Vector2(1.68, 1.10)
		"cooler_exchange", "freezer_reserve":
			site = Venues.NORTHLINE
			var reserve := family == "freezer_reserve"
			title = "Freezer Reserve Pull" if reserve else "Airlock Stock Exchange"
			brief = "Raise in the aisle, then extend into the rack. Retract and back clear before lowering for the airlock." if reserve \
				else "Carry stock through both offset doors. Keep the airlock clear for the next load."
			base.freight = "Frozen reserve" if reserve else "Chilled stock"
			base.mass = 735.0 if reserve else 390.0
			base.cargo_kind = "wrapped"
			base.cargo_colour = Color("789ca9")
			base.deadline = 1020.0 if reserve else 840.0
			sources = _row([-8.5, -5.5, -2.5, 0.0, 2.5, 5.5, 8.5], -8.1)
			destinations = _row([-7.2, -4.8, -2.4, 0.0, 2.4, 4.8, 7.2], 9.6)
			if reserve:
				minimum = 1
				maximum = 2
				base.truck_required = Truck.REACH
				base.venue_shelves = true
				base.specialist = true
				sources = []
				for x: float in Venues.SHELF_X:
					sources.append(Vector3(x, Venues.SHELF_LEVELS[rng.randi_range(0, Venues.SHELF_LEVELS.size() - 1)], Venues.SHELF_Z))
			elif rng.randi_range(0, 1) == 0:
				var fridge := sources
				sources = destinations
				destinations = fridge
		"freight_transfer", "outbound_manifest":
			site = Venues.FOUNDRY
			var manifest := family == "outbound_manifest"
			title = "Outbound Trailer Manifest" if manifest else "Inbound Trailer Break-down"
			brief = "Load the narrow trailer from the nose back. Stamp each load at Foundry Check-in." if manifest \
				else "Empty the inbound trailer from the door inwards. Sort the freight to the assigned lanes."
			base.freight = "Mixed outbound freight" if manifest else "Inbound cartons"
			base.mass = 690.0 if manifest else 455.0
			base.ordered = true
			base.low_mast = true
			base.deadline = 960.0 if manifest else 840.0
			maximum = 3
			var staging := _row([-6.9, -4.1, -1.3, 1.5, 4.3], 8.6) + _row([-4.1, 1.5], 11.9)
			var inbound := [Vector3(-5.5, 0, -8.15), Vector3(-5.5, 0, -10.65), Vector3(-5.5, 0, -13.3)]
			var outbound := [Vector3(4.35, 0, -13.6), Vector3(4.35, 0, -11.1), Vector3(4.35, 0, -8.55)]
			sources = staging if manifest else inbound
			destinations = outbound if manifest else staging
			if manifest:
				minimum = 1
				base.truck_required = Truck.STAND_UP
				base.dock_check_in = true
				if rng.randi_range(0, 2) == 0:
					sources = inbound
					title = "Trailer-to-Trailer Transfer"
					brief = "Unload from the inbound door inwards. Fill the narrow trailer from the nose back and stamp each load."
		_:
			return _industrial_job(family, base, rng)
	var offer := _floor(base, sources, destinations, title, brief, minimum, maximum, rng)
	var count: int = offer.pickups.size()
	if site == Venues.FOUNDRY and (sources[0] as Vector3).z < 0.0:
		var first := rng.randi_range(0, sources.size() - count)
		offer.pickups = sources.slice(first, first + count)
	if family == "outbound_manifest":
		offer.drops = destinations.slice(0, count)
	offer.venue = site
	offer.site = Venues.SITES[site].label
	offer.customer = Venues.SITES[site].customer
	offer.start = Venues.world(site, Vector3(-0.25, 0.407, 5.70) if site == Venues.NORTHLINE else Vector3(0, 0.407, 2.60))
	for index: int in count:
		offer.pickups[index] = Venues.world(site, offer.pickups[index])
		offer.drops[index] = Venues.world(site, offer.drops[index])
		if site == Venues.PINE:
			var door: Vector3 = offer.pickups[index] if family == "empty_crates" else offer.drops[index]
			var local_x: float = door.x - Venues.SITES[site].x
			offer.numbers[index] = ("V" if family == "empty_crates" else ("A" if local_x < -3.05 else ("C" if local_x > 3.05 else "B"))) \
				+ str(index + 1)
	return offer


static func _industrial_job(family: String, base: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var site: String
	var title: String
	var brief: String
	var sources: Array
	var destinations: Array
	var minimum := 2
	var maximum := 4
	var start := Vector3(0, 0.407, 5.0)
	match family:
		"precast_sort", "crane_sequence", "heavy_castings":
			site = Venues.GRANITE
			var sequence := family != "precast_sort"
			title = "Crane Pickup Sequence" if sequence else "Precast Yard Sort"
			brief = "Set the long castings on the raised supports in numbered order. Use the gravel loop around the crane." \
				if sequence else "Carry the long castings low around the crane. Leave their heavy end clear of the barrier."
			base.cargo_kind = "casting"
			base.freight = "Offset precast castings"
			base.cargo_colour = Color("9b9687")
			var heavy := family == "heavy_castings"
			base.mass = 3850.0 if heavy else (2230.0 if sequence else 1390.0)
			base.truck_required = Truck.INDUSTRIAL if heavy else (Truck.ROUGH_HEAVY if sequence else Truck.ROUGH_NIMBLE)
			base.ordered = sequence
			base.bay_half = Vector2(2.08, 1.12)
			base.deadline = 1050.0
			sources = _row([-13.0, -7.8, -2.6, 2.6, 7.8, 13.0], -18.6)
			destinations = _row([-12.5, -7.5, -2.5, 2.5, 7.5, 12.5], 15.8)
			if sequence:
				destinations = destinations.map(func(at: Vector3) -> Vector3: return at + Vector3.UP * 0.28)
			start.x = 8.7
		"glass_thresholds", "bottling_returns":
			site = Venues.MERIDIAN
			var glass := family == "glass_thresholds"
			title = "Glass over Dock Plates" if glass else "Bottling Line Returns"
			brief = "Cross the dock plates slowly. Set the glass down gently at the marked doors." if glass \
				else "Take empty cases back to bottling. Keep the east return lane clear by parking them in their bays."
			base.freight = "Bottled glass" if glass else "Empty beverage cases"
			base.cargo_kind = "glass" if glass else "crates"
			base.cargo_colour = Color("60846d")
			base.mass = 545.0 if glass else 195.0
			if glass:
				base.damage_speed = 0.95
			sources = _row([-9.0, -5.2, -1.4, 2.4, 7.8, 10.7], -12.5)
			destinations = _row([-9.0, -5.2, -1.4, 2.4, 7.8, 10.7], 12.5)
			if not glass:
				var cases := sources
				sources = destinations
				destinations = cases
				start.z = 6.8
			start.x = 8.5
		"coil_cradles", "machine_clearance":
			site = Venues.REDSTONE
			var coils := family == "coil_cradles"
			title = "Coil Cradle Transfer" if coils else "Machine Skid Inspection"
			brief = "Take the coil cradles around the inspection shed. Insert the forks all the way and travel low." if coils \
				else "Bring machine skids to the numbered inspection bays, with clearance on both sides."
			base.freight = "Coil cradles" if coils else "Machine skids"
			base.cargo_kind = "coil" if coils else "machine_skid"
			base.cargo_colour = Color("ac6b56")
			var centre := [0.60, 0.90, 1.20][rng.randi_range(0, 2)] as float
			base.load_centre = centre
			base.mass = {0.60: 6900.0, 0.90: 5400.0, 1.20: 4300.0}[centre] if coils else 4650.0
			base.truck_required = Truck.INDUSTRIAL
			base.bay_half = Vector2(1.57, 1.36)
			base.deadline = 1140.0
			sources = _row([-17.5, -12.0, -6.5, -1.0, 4.5, 10.0, 15.5], -19.5)
			destinations = _row([-17.5, -12.0, -6.5, -1.0, 4.5, 10.0, 15.5], 16.0)
			start.x = 9.0
		"rail_shed_skids", "empty_inspection", "empty_stack":
			site = Venues.PORT_MASON
			var containers := family != "rail_shed_skids"
			var stack := family == "empty_stack"
			if containers:
				title = "Empty Container Stacking" if stack else "Empty Container Inspection"
				brief = "Align the four locks. Pull around behind the marked stack. Set all four corners down before unlocking." if stack \
					else "Align the four locks. Take each empty to an inspection lane and set it fully down before unlocking."
				base.truck_required = Truck.HANDLER
				base.cargo_kind = "container"
				base.cargo_colour = Color("92704a")
				base.freight = "Empty 20-foot containers"
				base.mass = 2250.0
				base.bay_half = Venues.PORT_STACK_HALF if stack else Venues.PORT_TRANSFER_HALF
				base.stack = stack
				minimum = 1
				maximum = 3
				base.deadline = 1290.0
				sources = _row([-21.0, -11.5, -2.0, 7.5, 17.0], -22.5)
				destinations = _row([-20.0, -10.5, -1.0, 8.5, 18.0], 17.5 if stack else 20.0)
				if stack:
					destinations = destinations.map(func(at: Vector3) -> Vector3: return at + Vector3.UP * Pallet.CONTAINER_SIZE.y)
			else:
				title = "Rail Shed Skids"
				brief = "Bring the equipment skids to the railside shed. Keep the marked tracks clear."
				base.cargo_kind = "wrapped"
				base.cargo_colour = Color("727b70")
				base.freight = "Wrapped equipment skids"
				base.mass = 530.0
				sources = _row([8.0, 12.0, 16.0, 20.0], -14.0) + _row([11.0, 15.0, 19.0], -17.0)
				destinations = [Vector3(20.2, 0, 1.5), Vector3(20.2, 0, 4.0), Vector3(20.2, 0, 6.5),
					Vector3(17.6, 0, 1.5), Vector3(17.6, 0, 4.0), Vector3(17.6, 0, 6.5)]
			start.x = 7.6
		_:
			return {}
	var offer := _floor(base, sources, destinations, title, brief, minimum, maximum, rng)
	offer.venue = site
	offer.site = Venues.SITES[site].label
	offer.customer = Venues.SITES[site].customer
	offer.start = Venues.world(site, start)
	offer.heading = PI if family == "bottling_returns" else 0.0
	for index: int in offer.pickups.size():
		offer.pickups[index] = Venues.world(site, offer.pickups[index])
		offer.drops[index] = Venues.world(site, offer.drops[index])
		if offer.get("cargo_kind") == "container":
			offer.numbers[index] = ("S" if offer.stack else "I") + str(index + 1)
	return offer


static func _row(lanes: Array, z: float) -> Array:
	var points := []
	for x: float in lanes:
		points.append(Vector3(x, 0, z))
	return points


static func _floor(base: Dictionary, sources: Array, destinations: Array, title: String, brief: String,
		minimum: int, maximum: int, rng: RandomNumberGenerator) -> Dictionary:
	var count := rng.randi_range(minimum, mini(maximum, mini(sources.size(), destinations.size())))
	var offer := base.duplicate(true)
	offer.name = title
	offer.brief = brief
	offer.pickups = _draw(sources, count, rng)
	offer.drops = _draw(destinations, count, rng)
	offer.numbers = []
	for index: int in count:
		offer.numbers.append("%02d" % (index + 1))
	return offer


static func _specialist(family: String, rng: RandomNumberGenerator) -> Dictionary:
	var base: Dictionary = Contracts.BOOK[family]
	var sources: Array = base.pickups
	var destinations: Array = base.drops
	var title: String = base.name
	var brief: String = base.brief
	var count := rng.randi_range(2, sources.size())
	match family:
		"transfer_stands":
			destinations = JUNIPER_SOUTH
		"heavy_restock":
			destinations = [base.drops[0], base.drops[2], CEDAR_SOUTH[0], CEDAR_SOUTH[1], CEDAR_SOUTH[4]]
			brief = "Take the castings to outbound. Check the height at each pickup and delivery bay."
		"high_bay_clearance":
			destinations = [base.drops[0], base.drops[1], CEDAR_SOUTH[0], CEDAR_SOUTH[4]]
			sources = sources.duplicate()
			for index: int in sources.size():
				var pick: Vector3 = sources[index]
				pick.y = [3.15, 3.40, 3.65, 3.95, 4.15][rng.randi_range(0, 4)]
				sources[index] = pick
			count = rng.randi_range(1, 2)
		"wet_apron_transfer":
			sources = [base.pickups[0], base.pickups[1], base.pickups[2], Vector3(30, 0, -9.25)]
		"timber_sort", "timber_haul":
			sources = _timber_pads(sources, -1.0, rng)
			destinations = _timber_pads(destinations, 1.0, rng)
			if rng.randi_range(0, 1) == 0:
				var north := sources
				sources = destinations
				destinations = north
				title = "Yard Stock Return" if family == "timber_sort" else "Mill Equipment Return"
				brief = "Bring the stock back north and set it down on the level loading pads."
				base = base.duplicate()
				base.heading = PI
			if family == "timber_haul" and rng.randi_range(0, 2) == 0:
				var stand: Vector3 = destinations[1]
				stand.y = 0.48
				destinations[1] = stand
				brief = "Take the mill equipment to the laydown pads. One drive unit goes on the raised stand."
		"trailer_loading":
			brief = "Start with Load 1 at the trailer nose, then work back in load number order. Stamp each load at D2 Check-in."
			sources = [base.pickups[0], base.pickups[1], base.pickups[2], Vector3(-6.65, 0, 4.30),
				Vector3(-6.60, 0, -3.30), Vector3(6.65, 0, 3.55)]
	var offer := _floor(base, sources, destinations, title, brief, count, count, rng)
	if family == "trailer_loading":
		offer.drops = destinations.slice(0, count)
		offer.numbers = base.numbers.slice(0, count)
		offer.ordered = true
	return offer


static func _timber_pads(pads: Array, side: float, rng: RandomNumberGenerator) -> Array:
	var row := pads.duplicate()
	for index: int in row.size():
		if rng.randi_range(0, 1) == 0:
			var pad: Vector3 = row[index]
			pad.z = 8.75 * side
			row[index] = pad
	return row


static func _draw(values: Array, count: int, rng: RandomNumberGenerator) -> Array:
	var remaining := values.duplicate()
	var picked := []
	for index: int in count:
		var slot := rng.randi_range(0, remaining.size() - 1)
		picked.append(remaining.pop_at(slot))
	return picked


static func _clear_positions(offer: Dictionary) -> bool:
	var points: Array = offer.pickups + offer.drops
	for index: int in points.size():
		var point: Vector3 = points[index]
		for other_index: int in range(index + 1, points.size()):
			var offset: Vector3 = point - points[other_index]
			if absf(offset.x) < 1.38 and absf(offset.z) < 1.12:
				return false
		if offer.has("closure") and point.distance_to(offer.closure) < 2.0:
			return false
	if offer.get("rough_yard", false):
		# All positions on the apron use the ramp from its marked northern approach.
		return offer.pickups.all(func(at: Vector3) -> bool: return at.z < 0.0)
	return true


static func site_of(offer: Dictionary) -> String:
	if offer.has("venue"):
		return offer.venue
	if offer.get("yard", false):
		return JUNIPER
	if offer.get("shop", false):
		return ALDER
	if offer.get("timber_yard", false):
		return WILLOW
	return CEDAR


static func signature(offer: Dictionary) -> String:
	var site := site_of(offer)
	var added := Venues.SITES.has(site)
	var centre: float = Venues.SITES[site].x if added else \
		{CEDAR: 0.0, JUNIPER: 30.0, ALDER: Contracts.SHOP_X, WILLOW: Contracts.TIMBER_X}[site]
	var original := _route_key(offer, centre, 1)
	var reflected := original if added else _route_key(offer, centre, -1)
	var canonical := original if original < reflected else reflected
	var flags := [_handling(offer), offer.get("ordered", offer.get("dock_check_in", false)), offer.get("high_bay", false),
		offer.get("rough_yard", false), offer.get("dock_check_in", false)]
	if offer.get("two_crew", false):
		flags.append("two_crew")
	if added:
		flags.append(offer.get("cargo_kind", ""))
		if offer.has("load_centre"):
			flags.append(offer.load_centre)
	return ("%s:%s:%s" % [site, str(flags), canonical]).sha256_text().substr(0, 32)


static func _route_key(offer: Dictionary, centre: float, side: int) -> String:
	var pairs := PackedStringArray()
	for index: int in offer.pickups.size():
		pairs.append(_position_key(offer.pickups[index], centre, side) + ">" + _position_key(offer.drops[index], centre, side))
	if not offer.get("ordered", offer.get("dock_check_in", false)):
		pairs.sort()
	if offer.has("closure"):
		pairs.append("barrier:" + _position_key(offer.closure, centre, side))
	return ";".join(pairs)


static func _position_key(at: Vector3, centre: float, side: int) -> String:
	return "%d,%d,%d" % [roundi((at.x - centre) * side), roundi(at.y * 4.0), roundi(at.z)]


static func _handling(offer: Dictionary) -> int:
	if offer.has("damage_speed"):
		return 1
	if offer.has("fork_fit"):
		return 2
	if offer.get("timber", false):
		return 3
	if offer.get("steel", false):
		return 4
	return 0


static func _traits(offer: Dictionary) -> Array:
	var site := site_of(offer)
	var directions := 0
	var lane_change := false
	var crosses_site := false
	var raised_in := false
	var raised_out := false
	for index: int in offer.pickups.size():
		var from: Vector3 = offer.pickups[index]
		var to: Vector3 = offer.drops[index]
		if site == JUNIPER and (from.z < 0.0) == (to.z < 0.0):
			directions |= 1
		elif to.z < from.z - 3.0:
			directions |= 2
		elif to.z > from.z + 3.0:
			directions |= 4
		else:
			directions |= 1
		crosses_site = crosses_site or (from.z < 0.0) != (to.z < 0.0)
		lane_change = lane_change or absf(to.x - from.x) > (5.0 if site == CEDAR else 2.0)
		raised_in = raised_in or from.y >= 0.30
		raised_out = raised_out or to.y >= 0.30
	var handling := [raised_in, raised_out, _handling(offer)]
	if offer.has("load_centre"):
		handling.append(offer.load_centre)
	return [site, [directions, lane_change, crosses_site], handling,
		[offer.pickups.size(), offer.get("ordered", false)], [offer.has("closure"), offer.get("rough_yard", false),
			offer.get("high_bay", false), offer.get("dock_check_in", false), offer.get("cargo_kind", "")]]


static func _novelty(traits: Array, recent: Array, board_traits: Array) -> int:
	var score := traits.size()
	for other: Array in recent:
		score = mini(score, _distance(traits, other))
	for other: Array in board_traits:
		score = mini(score, _distance(traits, other))
	return score


static func _distance(first: Array, second: Array) -> int:
	var distance := 0
	for index: int in first.size():
		distance += int(first[index] != second[index])
	return distance
