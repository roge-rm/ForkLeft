extends RefCounted

const Contracts := preload("res://scripts/contracts.gd")
const Truck := preload("res://scripts/truck.gd")

const VERSION := 1
const LEGACY_WALLET_MULTIPLIER := 4
const MINI_TRADE := 5500
# Offers carrying these terms pay a grade bonus against a target time.
# Offers without them keep the per-minute clean bonus they were quoted with.
const GRADE_TERMS := 1
# Share of quoted gross paid for zero, one, two and three stars.
const GRADE_SHARE: Array[float] = [0.0, 0.0, 0.05, 0.15]
# Target time as a share of the estimated careful time. Tune after timing real shifts on a phone.
const TARGET_SCALE := 0.85
# Every target leaves at least this share of the deadline unused.
const TARGET_DEADLINE_MARGIN := 0.2
# Priority work from clients at standing 3 or more pays this much more.
const PRIORITY_PAY := 1.15
# Share of quoted gross paid for winning a two-crew shift against Holt Lifting.
const CREW_SHARE := 0.12
# Share of quoted gross paid as a premium for each shift condition (see JobBoard.CONDITIONS).
const CONDITION_SHARE := {"night": 0.15, "rain": 0.08, "night rain": 0.23}
# Purchase price, first dealer day, rental per shift, running cost.
const STOCK := {
	Truck.STARTER: [0, 1, 0, 40],
	Truck.COMPACT: [9500, 1, 150, 50],
	Truck.COUNTERBALANCE: [14500, Contracts.EXPANSION_DAY, 210, 90],
	Truck.REACH: [15500, Contracts.REACH_DAY, 260, 70],
	Truck.PNEUMATIC: [24000, Contracts.PNEUMATIC_DAY, 320, 140],
	Truck.ROUGH_NIMBLE: [34000, Contracts.TIMBER_NIMBLE_DAY, 430, 180],
	Truck.ROUGH_HEAVY: [36000, Contracts.TIMBER_HEAVY_DAY, 560, 250],
	Truck.STAND_UP: [12000, Contracts.STAND_UP_DAY, 190, 55],
	Truck.INDUSTRIAL: [42000, Contracts.INDUSTRIAL_DAY, 1050, 350],
	Truck.HANDLER: [90000, Contracts.HANDLER_DAY, 1950, 680],
}

# Per-truck upgrades at the Dealer: base price for a light truck, in the order the Dealer lists them.
const UPGRADES := {
	"fork_camera": 900, "fork_laser": 350, "blue_spot": 400, "grip_tires": 600, "quiet_drive": 200,
}
# A new coat of paint, any colour including the factory one.
const PAINT_PRICE := 150
# Upgrade and paint prices go up a little for bigger trucks.
const UPGRADE_SCALE := {
	Truck.PNEUMATIC: 1.2, Truck.ROUGH_NIMBLE: 1.2, Truck.ROUGH_HEAVY: 1.2,
	Truck.INDUSTRIAL: 1.5, Truck.HANDLER: 1.5,
}
# Truck wear: an owned truck's condition runs from 100 down. Below WEAR_FLOOR the lift slows and
# running cost rises, reaching WEAR_LIFT and WEAR_RUNNING more at 0.
const WEAR_FLOOR := 60
const WEAR_LIFT := 0.85
const WEAR_RUNNING := 0.30
# Wear points for one hard contact: 1 for a bump just over the warning threshold, up to 3.
const CONTACT_WEAR_MAX := 3
# Severity (contact impulse over the warning threshold) for each extra wear point past the first.
const CONTACT_WEAR_STEP := 1.5
# Dealer service per point of condition restored on a light truck, scaled by UPGRADE_SCALE.
const SERVICE_PER_POINT := 12


static func money(amount: int) -> String:
	var digits := str(absi(amount))
	var formatted := ""
	while digits.length() > 3:
		formatted = "," + digits.right(3) + formatted
		digits = digits.left(-3)
	return "%sC$%s%s" % ["−" if amount < 0 else "", digits, formatted]


static func price(profile: int) -> int:
	return STOCK[profile][0]


static func dealer_day(profile: int) -> int:
	return STOCK[profile][1]


## Price of upgrade `id` for a truck, in tens.
static func upgrade_price(id: String, profile: int) -> int:
	return roundi(UPGRADES[id] * UPGRADE_SCALE.get(profile, 1.0) / 10.0) * 10


static func paint_price(profile: int) -> int:
	return roundi(PAINT_PRICE * UPGRADE_SCALE.get(profile, 1.0) / 10.0) * 10


## Wear points for one hard contact. Severity is the contact impulse over the warning threshold, 1.0 at it.
static func contact_wear(severity: float) -> int:
	return clampi(1 + floori(clampf(severity - 1.0, 0.0, 10.0) / CONTACT_WEAR_STEP), 1, CONTACT_WEAR_MAX)


## How far a truck is into wear: 0 at WEAR_FLOOR or above, 1 at condition 0.
static func wear_share(condition: int) -> float:
	return clampf(float(WEAR_FLOOR - condition) / WEAR_FLOOR, 0.0, 1.0)


## Lift speed multiplier for a truck's condition.
static func wear_lift(condition: int) -> float:
	return 1.0 - (1.0 - WEAR_LIFT) * wear_share(condition)


## Extra running cost from wear, on top of the truck's own running cost.
static func wear_running(running: int, condition: int) -> int:
	return roundi(running * WEAR_RUNNING * wear_share(condition))


## Dealer service from `condition` back to 100.
static func service_price(profile: int, condition: int) -> int:
	return roundi(maxi(0, 100 - condition) * SERVICE_PER_POINT * UPGRADE_SCALE.get(profile, 1.0))


static func price_offer(offer: Dictionary) -> void:
	var handling := 0.0
	var count: int = offer.pickups.size()
	for index: int in count:
		var pickup: Vector3 = offer.pickups[index]
		var drop: Vector3 = offer.drops[index]
		handling += Vector2(pickup.x, pickup.z).distance_to(Vector2(drop.x, drop.z)) * 2.0
		handling += (maxf(0.0, pickup.y) + maxf(0.0, drop.y)) * 26.0

	var callout := 160
	var package := 420
	var per_load := 80
	var transport := 0
	var cap := 890
	if offer.get("steel", false) or offer.get("high_bay", false) or offer.get("timber", false) or offer.get("venue_shelves", false) or offer.get("cargo_kind") == "casting":
		callout = 440
		package = 1200
		per_load = 420
		transport = 180
		cap = 3800
	elif offer.get("standing", false):
		callout = 240
		package = 470
		per_load = 120
		cap = 1140
	elif offer.has("fork_fit") or offer.get("dock_check_in", false) or offer.has("damage_speed") \
			or offer.get("family") == "freight_transfer":
		callout = 245
		package = 545
		per_load = 245
		transport = 60
		cap = 1950
	if offer.get("dock_check_in", false):
		per_load += 110
	if offer.get("cargo_kind") == "bundle":
		package += 100
		cap += 110
	if offer.get("rough_yard", false) or offer.get("timber_yard", false):
		transport += 180
	if offer.mass >= 2000.0:
		callout = 700
		package = 1480
		per_load = 890
		transport = 760
		cap = 7500
	if offer.get("truck_required") == Truck.INDUSTRIAL:
		callout = 1000
		package = 2670
		per_load = 1400
		transport = 1300
		cap = 9300
	elif offer.get("cargo_kind") == "container":
		callout = 1800
		package = 3680
		per_load = 2500
		transport = 1950
		cap = 12400
	if offer.get("yard", false):
		handling += count * 12.0
	if offer.has("closure"):
		handling += 35.0
	var gross := mini(cap, package + per_load * count + roundi(handling / 10.0) * 10)
	if offer.get("priority", false):
		gross = roundi(gross * PRIORITY_PAY / 10.0) * 10
	offer.callout = callout
	offer.rate = (gross - callout) / count
	offer.transport = transport
	var quoted: int = callout + offer.rate * count
	offer.terms = GRADE_TERMS
	offer.target = target_seconds(offer)
	offer.grade_bonus = GRADE_SHARE.map(func(share: float) -> int: return roundi(quoted * share))
	offer.bonus_rate = 0
	offer.bonus_cap = offer.grade_bonus[3]
	if offer.get("two_crew", false):
		offer.crew_bonus = roundi(quoted * CREW_SHARE / 10.0) * 10
	if CONDITION_SHARE.has(offer.get("condition", "")):
		offer.condition_pay = roundi(quoted * CONDITION_SHARE[offer.condition] / 10.0) * 10
	# A write-off loses both labour and stock value. Cap total exposure per shift.
	offer.loss = mini(roundi(offer.rate * (0.55 if offer.has("damage_speed") else 0.40)),
		maxi(0, (callout + 400 - transport) / count))
	if offer.get("truck_required") == Truck.INDUSTRIAL or offer.get("cargo_kind") == "container":
		offer.loss = mini(850, roundi(offer.rate * 0.24))


static func graded(offer: Dictionary) -> bool:
	return offer.get("terms", 0) == GRADE_TERMS


## Careful time for a shift: travel between pickup and bay, lift height and check-in stamps.
static func estimated_seconds(offer: Dictionary) -> float:
	var seconds := 40.0
	for index: int in offer.pickups.size():
		var from: Vector3 = offer.pickups[index]
		var to: Vector3 = offer.drops[index]
		seconds += 45.0 + Vector2(from.x, from.z).distance_to(Vector2(to.x, to.z)) * 1.5
		seconds += (from.y + to.y) * 12.0
	seconds += 20.0 * offer.pickups.size() if offer.get("dock_check_in", false) or offer.get("stack", false) else 0.0
	return seconds


## Target time in whole five seconds, always inside the deadline.
static func target_seconds(offer: Dictionary) -> float:
	var brisk := ceilf(estimated_seconds(offer) * TARGET_SCALE / 5.0) * 5.0
	return minf(brisk, floorf(offer.deadline * (1.0 - TARGET_DEADLINE_MARGIN) / 5.0) * 5.0)


## Stars for a finished shift: 1 for every load delivered, 2 when also free of hard contacts
## and dropped loads, 3 when also at or under the target.
static func grade(offer: Dictionary, delivered: int, drops: int, elapsed: float, contacts: int) -> int:
	if delivered < offer.pickups.size():
		return 0
	if drops > 0 or contacts > 0:
		return 1
	if elapsed > offer.get("target", 0.0):
		return 2
	return 3


## Bonus for a finished shift under the terms the offer was quoted with.
static func shift_bonus(offer: Dictionary, stars: int, elapsed: float) -> int:
	if graded(offer):
		return offer.grade_bonus[stars]
	# Old terms paid for every load delivered, whatever the handling.
	if stars < 1:
		return 0
	var minutes_saved := floori(maxf(0.0, offer.deadline - elapsed + 0.00001) / 60.0)
	return mini(minutes_saved * int(offer.bonus_rate), offer.bonus_cap)


## Condition is the owned truck's; rentals always run at 100. Running includes the wear share.
static func equipment_quote(offer: Dictionary, profile: int, rented: bool, condition := 100) -> Dictionary:
	var rental: int = STOCK[profile][2] if rented else 0
	var running: int = STOCK[profile][3]
	# Light work pays for the class of machine it needs.
	if offer.callout == 160:
		running = mini(running, 90)
	var wear := 0 if rented else wear_running(running, condition)
	running += wear
	var gross: int = offer.callout + offer.rate * offer.pickups.size()
	var quote := {
		"truck": profile, "rental": rental, "running": running,
		"transport": offer.transport, "gross": gross, "net": gross - rental - running - offer.transport,
	}
	if wear > 0:
		quote.wear_cost = wear
	return quote


## Night or rain premium for the loads delivered, in tens. The full premium is frozen with the offer.
## A rush load on top of the offer's own loads adds nothing.
static func condition_pay(offer: Dictionary, delivered: int) -> int:
	var full: int = offer.get("condition_pay", 0)
	if full <= 0 or offer.get("pickups", []).is_empty():
		return 0
	var count: int = offer.pickups.size()
	return roundi(full * mini(delivered, count) / float(count) / 10.0) * 10


## Crew bonus is the two-crew win line, frozen with the offer. Event pay is overtime from a shift event.
static func settlement(offer: Dictionary, quote: Dictionary, delivered: int, bonus: int, dock_credit: int, charges: int,
		crew_bonus := 0, event_pay := 0) -> Dictionary:
	var labour := delivered * int(offer.rate)
	var callout: int = offer.callout if delivered > 0 or charges > 0 else 0
	var premium := condition_pay(offer, delivered)
	return {
		"labour": labour, "callout": callout, "running": quote.running,
		"transport": quote.transport, "rental": quote.rental, "condition_pay": premium,
		"wear_cost": quote.get("wear_cost", 0),
		"net": callout + labour + bonus + dock_credit + crew_bonus + event_pay + premium - charges - quote.running
			- quote.transport - quote.rental,
	}
