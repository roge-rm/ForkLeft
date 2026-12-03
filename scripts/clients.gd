extends RefCounted

## Client standing and the short messages clients send between shifts.
##
## Standing rules, one step per shift at most:
## - Every client starts at 2.
## - A shift with every load in, no write-offs and two or more stars raises it by 1.
##   Old ungraded shifts count when every load is in and nothing was written off.
## - A shift with a write-off, or with loads left when the clock ran out or you clocked out,
##   lowers it by 1. A one-star shift leaves it where it is.
## - Standing 3 opens priority work: some of that client's offers pay
##   Economy.PRIORITY_PAY times the usual gross.
## - Standing 5 gives a standing contract: a regular shift in the board's first slot. Cedar's is
##   its receiving route, other clients get a priority job. Several clients at 5 take turns by day.
## - A drop to 1 or 0 makes the client quiet for QUIET_DAYS boards: half the offers they
##   would get go to someone else. They still offer work.

const DEFAULT := 2
const TOP := 5
const PRIORITY := 3
const REGULAR := 5
const QUIET_LEVEL := 1
const QUIET_DAYS := 3
# Chance that an offer from a client at standing 3 or more is priority work.
const PRIORITY_CHANCE := 0.35
const MESSAGE_LIMIT := 20
const DISPATCH := "Dispatch"
const DEALER := "Dealer"

const SHORT_NAMES := {
	"Cedar Wholesale": "Cedar", "Juniper Freight": "Juniper", "Alder Machine Works": "Alder",
	"Willow Timber": "Willow", "Pine Market Produce": "Pine Market", "Riverbend Building Supply": "Riverbend",
	"Northline Cold Storage": "Northline", "Foundry Cross-dock": "Foundry", "Granite Precast": "Granite",
	"Meridian Beverage Plant": "Meridian", "Redstone Steel Service Centre": "Redstone",
	"Port Mason Intermodal": "Port Mason",
}
const FOREMEN := {
	"Cedar Wholesale": "Marg", "Juniper Freight": "Dev", "Alder Machine Works": "Tomasz",
	"Willow Timber": "Ray", "Pine Market Produce": "Lucie", "Riverbend Building Supply": "Gord",
	"Northline Cold Storage": "Priya", "Foundry Cross-dock": "Sam", "Granite Precast": "Andre",
	"Meridian Beverage Plant": "Jo", "Redstone Steel Service Centre": "Hal", "Port Mason Intermodal": "Kat",
}

# Templates are filled from the career: {job}, {loads}, {lost}, {left}, {time}, {freight},
# {short}, {client}, {site} and {truck}.
const TEMPLATES := {
	"thanks": [
		"Three stars on {job}. Done in {time}, fastest we've had in a while. Thanks.",
		"{job} came in under the target and nothing got scuffed. Nice driving.",
		"The floor crew noticed how clean that was. Thanks for the quick work on {job}.",
		"In and out in {time} with every load square. Come back any time.",
		"Good shift. Everything landed where it should and the trucks left on time.",
		"That's how we like it done. {job} was tidy and quick.",
	],
	"good": [
		"All {loads} loads in and nothing damaged. Thanks for the careful work.",
		"{job} went fine. No need to rush next time either, we'd rather have it right.",
		"Everything checked in clean. We'll have more for you.",
		"Thanks for {job}. The bays were set right first time.",
	],
	"rough": [
		"Everything got here, but the racks took a few knocks. Easy on the turns.",
		"Loads are in. A couple came down harder than we'd like, so take it slower.",
		"We got it all, thanks. Watch the posts on the way through.",
	],
	"write_off": [
		"We wrote off {lost} on {job}. That comes off the invoice. Slow down around the bays.",
		"Not happy about the {freight} that came off the forks. Keep it low and steady.",
		"Damaged stock means paperwork for everyone. Please take more care.",
		"We had to bin {lost} from your shift. Our customer noticed.",
		"Rough shift. {lost} lost and the crew had to clean up. Let's not do that again.",
		"The insurance people asked about your shift. Keep the loads on the forks.",
	],
	"unfinished": [
		"We were still waiting on {left} when the clock ran out. Had to call someone else in.",
		"{job} wasn't finished. The trucks left short.",
		"We needed all {loads} loads moved. Plan the route before you start next time.",
		"You left {left} on the floor. Not ideal on a busy day.",
	],
	"priority": [
		"You've been reliable. We'll send you our priority work from now on, it pays better.",
		"We're putting you on our priority list. Rush jobs pay more.",
		"Good run of shifts. When something urgent comes up, you get the call first.",
	],
	"regular": [
		"We want you on a standing contract. There'll be a regular shift for you on the board.",
		"You're our first call now. Look for the regular shift on the board.",
		"Good work keeps adding up. We've set you up with a standing contract.",
	],
	"quiet": [
		"We're going to use other drivers for a few days.",
		"We'll call when we need you. It might be a while.",
		"Take a few days. We've got someone else covering for now.",
	],
	"heads_up": [
		"{short} has {freight} in this morning. It's on the board.",
		"Busy day at {short}. They have {freight} to move, if you want it.",
		"{short} called. They've got {freight} waiting and asked for you.",
	],
	"priority_heads_up": [
		"Priority job at {short} today for {freight}. It pays extra.",
		"{short} needs {freight} moved today. They're paying priority rates.",
	],
	"new_client": [
		"New client: {client}. Their {site} has work on the board today.",
		"{client} just signed on with us. Have a look at their {site}.",
		"We picked up {client}. Their first shift is on the board.",
	],
	"truck": [
		"The dealer has a {truck} on the lot now. It opens up new work.",
		"{truck} in at the dealer today, if you've got the cash.",
	],
	"holt": [
		"Holt Lifting did {job} for us since you didn't pick it up. We'll still call you first.",
		"We gave {job} to Holt Lifting. They were free and you weren't.",
		"Holt Lifting moved the {freight} for us. Grab the next one if you want it.",
		"Holt Lifting took {job}. No hard feelings, we just needed it done.",
		"Holt Lifting got {job}. Their quote was fine, but we'd rather have you.",
	],
	"welcome": [
		"Welcome aboard. Cedar has receiving work first thing. Take your time on the first few.",
	],
}


static func short_name(customer: String) -> String:
	return SHORT_NAMES.get(customer, customer)


static func standing(clients: Dictionary, customer: String) -> int:
	return clients.get(customer, {}).get("standing", DEFAULT)


static func quiet(clients: Dictionary, customer: String, day: int) -> bool:
	return day < int(clients.get(customer, {}).get("quiet_until", 0))


## Standing step for a settled receipt: +1, 0 or -1.
static func change(receipt: Dictionary) -> int:
	if int(receipt.get("charges", 0)) > 0 or int(receipt.get("delivered", 0)) < int(receipt.get("total", 0)):
		return -1
	return 1 if int(receipt.get("stars", 2)) >= 2 else 0


## Moves a client's standing and returns [before, after]. Next board day starts any quiet spell.
static func apply(clients: Dictionary, customer: String, step: int, next_day: int) -> Array:
	var record: Dictionary = clients.get(customer, {"standing": DEFAULT, "quiet_until": 0})
	var before: int = record.standing
	record.standing = clampi(before + step, 0, TOP)
	if step < 0 and record.standing <= QUIET_LEVEL:
		record.quiet_until = next_day + QUIET_DAYS
	clients[customer] = record
	return [before, record.standing]


static func meet(clients: Dictionary, customer: String) -> bool:
	if clients.has(customer):
		return false
	clients[customer] = {"standing": DEFAULT, "quiet_until": 0}
	return true


## What the next standing step opens, for the Clients page.
static func next_step(level: int) -> String:
	if level < PRIORITY:
		return "Priority work at %d" % PRIORITY
	if level < REGULAR:
		return "Priority work · Standing contract at %d" % REGULAR
	return "Priority work · Standing contract"


static func valid(clients: Variant, messages: Variant) -> bool:
	if not clients is Dictionary or not messages is Array or messages.size() > MESSAGE_LIMIT:
		return false
	for customer: Variant in clients:
		var record: Variant = clients[customer]
		if not customer is String or not record is Dictionary or not record.get("standing") is int \
				or record.standing < 0 or record.standing > TOP or not record.get("quiet_until", 0) is int:
			return false
	return messages.all(func(message: Variant) -> bool:
		return message is Dictionary and message.get("day") is int and message.get("from") is String \
			and message.get("text") is String and message.get("kind", "") is String)


## One or two messages for the board that just opened. Shift is the receipt just settled, or empty.
## Taken holds offers Holt Lifting took when the last board closed. The first one gets a message
## from its client, ahead of any news.
static func compose(day: int, seed_value: int, shift: Dictionary, contract: Dictionary, moved: Array,
		board: Array, new_clients: Array, opened_trucks: Array, taken := []) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, day, "messages"])
	var messages := []
	if not shift.is_empty():
		var customer: String = shift.customer
		var kind := _outcome(shift)
		if moved.size() == 2 and moved[1] != moved[0]:
			if moved[1] == REGULAR and moved[0] < REGULAR:
				kind = "regular"
			elif moved[1] == PRIORITY and moved[0] < PRIORITY:
				kind = "priority"
			elif moved[1] <= QUIET_LEVEL and moved[1] < moved[0]:
				kind = "quiet"
		var text := _fill(_pick(kind, rng), shift, contract)
		if kind == "quiet":
			text = _fill(_pick(_outcome(shift), rng), shift, contract) + " " + text
		messages.append(_message(day, _signed(customer), text, kind))
	if day == 1 and shift.is_empty():
		messages.append(_message(day, DISPATCH, TEMPLATES.welcome[0], "welcome"))
		return messages
	if not taken.is_empty():
		var lost: Dictionary = taken[0]
		messages.append(_message(day, _signed(lost.customer), _fill(_pick("holt", rng), {}, lost), "holt"))
		if messages.size() >= 2:
			return messages
	var news := {}
	if not new_clients.is_empty():
		var offer: Dictionary = board.filter(func(item: Dictionary) -> bool:
			return item.customer == new_clients[0]).front()
		news = _message(day, DISPATCH, _fill(_pick("new_client", rng), {}, offer), "new_client")
	elif not opened_trucks.is_empty():
		news = _message(day, DEALER, _pick("truck", rng).replace("{truck}", opened_trucks[0]), "truck")
	else:
		var priority := board.filter(func(item: Dictionary) -> bool:
			return item.get("priority", false) and not item.get("regular", false))
		if not priority.is_empty():
			news = _message(day, DISPATCH, _fill(_pick("priority_heads_up", rng), {}, priority[0]), "heads_up")
		elif not board.is_empty() and (messages.is_empty() or rng.randf() < 0.5):
			var offer: Dictionary = board[rng.randi_range(0, board.size() - 1)]
			news = _message(day, DISPATCH, _fill(_pick("heads_up", rng), {}, offer), "heads_up")
	if not news.is_empty():
		messages.append(news)
	return messages


static func _outcome(shift: Dictionary) -> String:
	if int(shift.get("charges", 0)) > 0:
		return "write_off"
	if int(shift.delivered) < int(shift.total):
		return "unfinished"
	var stars := int(shift.get("stars", 2))
	return "thanks" if stars >= 3 else ("good" if stars == 2 else "rough")


static func _signed(customer: String) -> String:
	return "%s · %s" % [FOREMEN[customer], customer] if FOREMEN.has(customer) else customer


static func _pick(kind: String, rng: RandomNumberGenerator) -> String:
	var options: Array = TEMPLATES[kind]
	return options[rng.randi_range(0, options.size() - 1)]


static func _message(day: int, from: String, text: String, kind: String) -> Dictionary:
	return {"day": day, "from": from, "text": text, "kind": kind}


static func _fill(template: String, shift: Dictionary, offer: Dictionary) -> String:
	var loads: int = offer.get("pickups", []).size()
	var lost := int(shift.get("losses", []).size())
	if lost == 0 and int(shift.get("charges", 0)) > 0:
		lost = maxi(1, int(shift.charges) / maxi(1, int(offer.get("loss", 1))))
	var left := int(shift.get("total", 0)) - int(shift.get("delivered", 0))
	var freight := str(offer.get("freight", "stock"))
	var lower := freight.left(1).to_lower() + freight.substr(1) if freight.length() > 1 \
		and freight.substr(1, 1) == freight.substr(1, 1).to_lower() else freight
	var seconds := floori(float(shift.get("time", 0.0)))
	var values := {
		"job": str(offer.get("name", "the job")), "loads": str(loads),
		"lost": "one load" if lost == 1 else "%d loads" % lost,
		"left": "one load" if left == 1 else "%d loads" % left,
		"time": "%d:%02d" % [seconds / 60, seconds % 60],
		"short": short_name(str(offer.get("customer", ""))), "client": str(offer.get("customer", "")),
		"site": str(offer.get("site", "site")).to_lower(), "freight": lower,
	}
	var text := template
	for key: String in values:
		text = text.replace("{%s}" % key, values[key])
	# A template may open on a placeholder that was filled in lower case.
	return text.left(1).to_upper() + text.substr(1)


## Keeps the newest messages, oldest first.
static func post(messages: Array, added: Array) -> Array:
	var all := messages + added
	return all.slice(maxi(0, all.size() - MESSAGE_LIMIT))
