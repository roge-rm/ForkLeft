extends RefCounted

## Holt Lifting, the rival firm.
##
## Quoting: from QUOTE_DAY, about one board in three has one offer, never regular or standing
## work, that carries "Holt Lifting is also quoting", decided when the board opens. If the board rolls over
## without you taking that job, Holt takes it and the client says so in their next message.
## It costs nothing else: standing doesn't move.
##
## Two crews: from CREW_DAY, some light floor jobs at Juniper's yard and Cedar become two-crew
## shifts. Holt's truck works its own lanes with its own two loads, and you get two loads clear
## of them. Whoever moves more loads clean wins. When both move them all, the first to finish
## wins. A win pays Economy.CREW_SHARE of the quoted gross as its own invoice line.

const NAME := "Holt Lifting"
const OPERATOR := "Wes"
const QUOTE_DAY := 2
const QUOTE_CHANCE := 0.35
const CREW_DAY := 3
const CREW_CHANCE := 0.2
const CREW_LOADS := 2
const WON := "won"
const LOST := "lost"
const TIED := "tied"
const RECORD_FIELDS := ["quotes_won", "quotes_lost", "crews_won", "crews_lost", "crews_tied"]

# Holt's truck start, its loads and the player's floor positions at each two-crew site.
# Holt's paths run along Z and change lanes in open floor (see rival.gd).
const CREW_SITES := {
	"juniper": {
		"start": Vector3(33.4, 0.407, 7.35),
		"plan": [
			{"pickup": Vector3(33.4, 0, 4.45), "bay": Vector3(33.4, 0, -8.1)},
			{"pickup": Vector3(30.0, 0, -5.3), "bay": Vector3(30.0, 0, -9.0)},
		],
		"north": [Vector3(27, 0, -5.30), Vector3(26.60, 0, -8.10)],
		"south": [Vector3(27, 0, 4.45), Vector3(27, 0, 7.65)],
		"player_start": Vector3(27, 0.407, 2.55),
		# Holt's own driving time with no waiting, in seconds.
		"pace": 55.0,
		"lanes": "the east lanes",
	},
	"cedar": {
		"start": Vector3(8.3, 0.407, -0.1),
		"plan": [
			{"pickup": Vector3(8.3, 0, -3.0), "bay": Vector3(8.3, 0, -9.0)},
			{"pickup": Vector3(5.4, 0, -4.0), "bay": Vector3(5.4, 0, -9.5)},
		],
		"north": [Vector3(-1.48, 0, -12.65), Vector3(0, 0, -12.65), Vector3(1.48, 0, -12.65),
			Vector3(-6.60, 0, -6.60), Vector3(-6.60, 0, -3.30), Vector3(0, 0, -4.10)],
		"south": [Vector3(-6.60, 0, 3.65), Vector3(-6.60, 0, 7.05), Vector3(-2.65, 0, 8.65),
			Vector3(0.20, 0, 8.55)],
		"pace": 40.0,
		"lanes": "the east aisle",
	},
}
const CREW_FAMILIES := {
	"juniper": ["yard_outbound", "gate_collection", "yard_sort", "shed_resort"],
	"cedar": ["morning_receiving", "floor_returns", "packing_transfer", "dock_staging", "outbound_resort"],
}
# Families that carry stock north at each site.
const NORTHBOUND := ["gate_collection", "packing_transfer"]


static func rng(seed_value: int, day: int, slot: int) -> RandomNumberGenerator:
	var made := RandomNumberGenerator.new()
	made.seed = hash([seed_value, day, slot, "holt"])
	return made


## The board slot Holt quotes on today, or -1.
static func quote_slot(seed_value: int, day: int, size: int) -> int:
	var picker := RandomNumberGenerator.new()
	picker.seed = hash([seed_value, day, "holt quote"])
	if day < QUOTE_DAY or picker.randf() >= QUOTE_CHANCE:
		return -1
	return picker.randi_range(0, size - 1)


static func can_crew(offer: Dictionary, site: String) -> bool:
	if not CREW_FAMILIES.has(site) or offer.get("family", "") not in CREW_FAMILIES[site]:
		return false
	if offer.get("regular", false) or offer.get("standing", false) or offer.get("priority", false):
		return false
	return (offer.pickups + offer.drops).all(func(at: Vector3) -> bool: return at.y == 0.0)


## The offer as a two-crew shift: two loads on the player's side of the site.
static func crew_offer(offer: Dictionary, site: String, picker: RandomNumberGenerator) -> Dictionary:
	var layout: Dictionary = CREW_SITES[site]
	var north: Array = layout.north.duplicate()
	var south: Array = layout.south.duplicate()
	var northbound: bool = offer.family in NORTHBOUND
	if offer.family in ["yard_sort", "shed_resort"]:
		northbound = picker.randi_range(0, 1) == 1
	var sources: Array = south if northbound else north
	var destinations: Array = north if northbound else south
	var crew := offer.duplicate(true)
	crew.erase("closure")
	crew.pickups = _draw(sources, CREW_LOADS, picker)
	crew.drops = _draw(destinations, CREW_LOADS, picker)
	crew.numbers = ["01", "02"]
	crew.two_crew = true
	if layout.has("player_start"):
		crew.start = layout.player_start
		crew.heading = 0.0
	crew.brief = "%s works %s with its own loads. Move more loads clean than Holt for a bonus." % [
		NAME, layout.lanes]
	return crew


static func _draw(values: Array, count: int, picker: RandomNumberGenerator) -> Array:
	var remaining := values.duplicate()
	var picked := []
	for index: int in count:
		picked.append(remaining.pop_at(picker.randi_range(0, remaining.size() - 1)))
	return picked


## Seconds Holt waits before each load, so a careful run at the target time is a close race.
static func pause(contract: Dictionary, site: String) -> float:
	var pace: float = CREW_SITES[site].pace
	return maxf(0.0, (float(contract.get("target", pace)) - pace) / CREW_LOADS)


## Two-crew result from clean loads on each side. Ties go to the first to finish them all.
static func result(player_loads: int, player_time: float, holt_loads: int, holt_time: float) -> String:
	if player_loads != holt_loads:
		return WON if player_loads > holt_loads else LOST
	if player_loads == CREW_LOADS and holt_time > 0.0:
		return WON if player_time < holt_time else LOST
	return TIED


static func record(value: Variant) -> Dictionary:
	var made := {}
	for field: String in RECORD_FIELDS:
		made[field] = int(value.get(field, 0)) if value is Dictionary else 0
	return made


static func valid(value: Variant) -> bool:
	return value is Dictionary and value.keys().all(func(field: Variant) -> bool:
		return field in RECORD_FIELDS and value[field] is int and value[field] >= 0)
