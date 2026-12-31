extends RefCounted

const Board := preload("res://scripts/job_board.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Economy := preload("res://scripts/career_economy.gd")
const Holt := preload("res://scripts/holt.gd")
const Truck := preload("res://scripts/truck.gd")
const CHAPTERS := ["Starting out", "Getting established", "Expanding", "Industrial work", "Major contractor", "The Big Contract"]
const REVISION := 1
# Title, layout, work, radio request. The index is the permanent mission number.
const JOBS := [
	[],
	["First Day", "morning_receiving", "Delivery", "Bay 02 is straight ahead, past the cartons."],
	["Mind the Paint", "dock_staging", "Delivery", "Fresh paint on the posts. Take the wide aisle or back around."],
	["The Wrong Pallet", "morning_receiving", "Retrieval", "Shift the two plain pallets. We need the one behind them."],
	["Last Truck Out", "trailer_loading", "Loading", "Fill D2 from the nose back. Stamp each load at Check-in."],
	["Closing Time", "produce_sort", "Delivery", "Clear the van lanes before closing. Watch the crossing."],
	["The Long Way Round", "yard_outbound", "Delivery", "Wait for the shuttle or cross at the far end."],
	["Up a Level", "shelf_top_up", "Stacking", "Set the cartons square on the stands. Pull clear slowly."],
	["Short Staffed", "empty_crates", "Production", "Keep the returns lane fed. Empty crates first."],
	["Clean-up Crew", "floor_returns", "Recovery", "Clear the spill and put the loose cartons back in their bays."],
	["Double Booked", "yard_outbound", "Competitive", "Wes has the other lane. Beat him back with two clean loads."],
	["Keys to the Yard", "trailer_loading", "Loading", "Load the moving van. Your new yard is ready."],
	["Off Centre", "line_changeover", "Delivery", "Slide the forks across to line up with the offset pockets."],
	["Two Stops", "split_orders", "Loading", "Keep the turn open while you fill both pickup orders."],
	["Empty Returns", "empty_crates", "Delivery", "Bring the empties back across the crossing."],
	["The Last Inch", "line_changeover", "Stacking", "Use side shift for the last few inches at the press."],
	["Heavy Morning", "heavy_outbound", "Heavy lifting", "Nine hundred kilos per load. Start braking early."],
	["Back It In", "outbound_manifest", "Loading", "Use the short truck. Check in after every load."],
	["Aisle Closed", "floor_returns", "Recovery", "Leave the blocked aisle clear and find another way round."],
	["Friday Afternoon", "packing_transfer", "Delivery", "Finish the returns. There might be one more call."],
	["In One Piece", "glass_thresholds", "Delivery", "Take the glass around the plates or crawl across them."],
	["By the Book", "outbound_manifest", "Loading", "Match the labels and stamp every load."],
	["Regular Business", "produce_sort", "Production", "Keep the coolers supplied through the lunch rush."],
	["Top Shelf", "freezer_reserve", "Stacking", "Extend at height. Pull the mast in before turning."],
	["Cold Chain", "cooler_exchange", "Delivery", "Stage the chilled stock clear of both airlock doors."],
	["After Dark", "gate_collection", "Delivery", "Follow the door lights. Brake before the wet paint."],
	["Broken Ground", "wet_apron_transfer", "Heavy lifting", "Take the loaded truck over the apron from the north."],
	["Fresh Cut", "timber_sort", "Delivery", "Keep the bundles clear of the deep ruts."],
	["Wide Load", "long_bundles", "Heavy lifting", "Watch both ends as you turn through the shed."],
	["Bottle Count", "bottling_returns", "Production", "Keep the empty cases moving back to bottling."],
	["Wes Has the Other Door", "morning_receiving", "Competitive", "Pick your first load. Wes has already started."],
	["Rescue Run", "timber_sort", "Recovery", "Recover the bundles from the wet lane."],
	["Frost Line", "freezer_reserve", "Retrieval", "Find the reserve stock high in the freezer."],
	["Storm Warning", "yard_outbound", "Loading", "Take the exposed stock first. Watch the wet steel."],
	["Mill Parts", "timber_haul", "Heavy lifting", "Keep the heavy drive units low across the crown."],
	["Just Fits", "machine_clearance", "Heavy lifting", "Line up the skid before entering the narrow aisle."],
	["In Crane Order", "crane_sequence", "Loading", "Stage the castings in crane order."],
	["Centre of Attention", "coil_cradles", "Heavy lifting", "Check the load centre before lifting each coil."],
	["Hold That Coil", "coil_cradles", "Stacking", "Centre the cradles on their saddles."],
	["False Start", "precast_sort", "Recovery", "Sort the displaced castings back onto dunnage."],
	["Corner Fittings", "empty_inspection", "Heavy lifting", "Lower onto all four corners, lock and lift."],
	["Yard Sale", "empty_stack", "Retrieval", "Lift the plain container off the marked one. Stack the marked empties."],
	["Soft Shoulder", "timber_haul", "Recovery", "Keep the truck on gravel as you recover the mill parts."],
	["Change of Plan", "machine_clearance", "Delivery", "The receiving door changed. Follow the new bay numbers."],
	["Night Train", "rail_shed_skids", "Loading", "Clear the rail shed before the night train arrives."],
	["The Tender", "freight_transfer", "Loading", "Empty the trailer from the door inwards."],
	["No Spare Bays", "outbound_resort", "Retrieval", "Clear the plain pallets from the staging bays. Reuse the vacant spaces."],
	["Live Line", "line_changeover", "Production", "Keep the presses running as you exchange stillages."],
	["Best Before", "produce_sort", "Retrieval", "Move the oldest stock first, in number order."],
	["Through the Night", "freezer_reserve", "Stacking", "Take the high stock through the airlock before dawn."],
	["Breakage Allowance", "glass_thresholds", "Delivery", "Bring the bottles in gently. No broken glass."],
	["It’ll Fit", "long_bundles", "Heavy lifting", "Try the side gate with the long packs."],
	["Shared Shift", "gate_collection", "Competitive", "Work alongside Wes. Clear both lanes."],
	["Last Casting", "crane_sequence", "Loading", "Feed the crane one casting at a time."],
	["Steel on Time", "machine_clearance", "Heavy lifting", "Keep the staging lane clear for the last skid."],
	["The Winning Bid", "empty_inspection", "Delivery", "Bring the empties through inspection to win the terminal bid."],
	["Groundwork", "rail_shed_skids", "Loading", "Clear the building supplies from the construction lane."],
	["Moving In", "rail_shed_skids", "Heavy lifting", "Take the machine skids to the new conveyor."],
	["Stock the Shed", "rail_shed_skids", "Production", "Feed the shed with the first customer orders."],
	["Clear the Quay", "empty_stack", "Stacking", "Stack the empties and leave the gate clear."],
	["First Departure", "rail_shed_skids", "Loading", "Bring the outbound order to the gate in number order."],
]


static func chapter(id: int) -> int:
	return (id - 1) / 11


static func available(done: Array, entry := 1) -> Array[int]:
	var choices: Array[int] = []
	for start: int in [1, 12, 23, 34, 45]:
		if start < entry:
			for id: int in range(start, start + 11):
				if id not in done:
					choices.append(id)
			continue
		if start not in done:
			choices.push_front(start)
			break
		if start == 1 and (2 not in done or 3 not in done):
			choices.append(2 if 2 not in done else 3)
			break
		var count := 1
		var group: Array[int] = []
		for id: int in range(start + 1, start + 10):
			if id in done:
				count += 1
			else:
				group.append(id)
		if start + 10 not in done:
			var current: Array[int] = []
			current.assign(group.slice(0, count + 1))
			if count >= 7:
				current.push_front(start + 10)
			current.append_array(choices)
			choices = current
			break
		choices.append_array(group)
	if 55 in done:
		for id: int in range(56, 61):
			if id not in done:
				choices.push_front(id)
				break
	return choices


static func stage(done: Array, entry := 1) -> int:
	var level := 1
	for id: int in [11, 22, 33, 44]:
		if id in done or id < entry:
			level += 1
	return level


static func mission(id: int, handling := {}) -> Dictionary:
	if id < 1 or id >= JOBS.size():
		return {}
	var row: Array = JOBS[id]
	var rng := RandomNumberGenerator.new()
	rng.seed = 17000 + id
	var job: Dictionary
	for attempt: int in 64:
		job = Board._candidate(row[1], id, rng)
		if Board._clear_positions(job):
			break
	if id in [10, 30, 52]:
		job = Holt.crew_offer(job, Board.site_of(job), rng)
	if id == 1:
		job = Contracts.ORIENTATION.duplicate(true)
		job.erase("orientation")
		job.family = "orientation"
		job.numbers = ["02"]
	elif id == 3:
		job.pickups = [Vector3(0, 0, -12.65)]
		job.start = Vector3(0, 0.407, -5.4)
		job.drops = [Vector3(0.2, 0, 8.55)]
		job.numbers = ["01"]
		job.blockers = [Vector3(-0.58, 0, -11.25), Vector3(0.58, 0, -11.25)]
	elif id == 9:
		job.erase("closure")
		job.pickups = [Vector3(-6.6, 0, -6.6), Vector3(6.65, 0, -6.2)]
		job.drops = [Vector3(-6.6, 0, 3.65), Vector3(6.65, 0, 3.55)]
		job.numbers = ["14", "18"]
		job.blockers = [Vector3(-6.6, 0, 3.65), Vector3(6.65, 0, 3.55)]
	elif id == 18:
		job.erase("closure")
		job.spill = Vector3(6.6, 0, 0.75)
	elif id == 19:
		job.event = Board._rush_event(job, rng)
	elif id == 31:
		job.start = Contracts.TIMBER_SORT.start
		job.heading = PI
		job.pickups = [Vector3(Contracts.TIMBER_X + 4.2, 0.09, -0.3), Vector3(Contracts.TIMBER_X + 4.2, 0.09, 1.9)]
		job.drops = [Contracts.TIMBER_SORT.drops[0], Contracts.TIMBER_SORT.drops[1]]
		job.numbers = ["E1", "E2"]
	elif id == 41:
		job.cover = job.pickups[0] + Vector3.UP * 2.59
	elif id == 46:
		job.pickups = [Board.CEDAR_SOUTH[0], Board.CEDAR_SOUTH[2], Board.CEDAR_SOUTH[4]]
		job.drops = [Board.CEDAR_SOUTH[1], Board.CEDAR_SOUTH[3], Board.CEDAR_SOUTH[5]]
		job.numbers = ["15", "16", "18"]
		job.blockers = job.drops.duplicate()
		job.start = Vector3(0, 0.407, 2.0)
	elif id == 56:
		job.cargo_kind = "bundle"
		job.mass = 565.0
		job.bay_half = Vector2(1.65, 1.1)
		job.truck_required = Truck.COUNTERBALANCE
		job.freight = "Lumber"
		job.pickups = [Vector3(453, 0, -14), Vector3(461, 0, -14)]
		job.drops = [Vector3(459, 0, 2), Vector3(459, 0, 8)]
		job.numbers = ["A1", "A2"]
	elif id == 57:
		job.cargo_kind = "machine_skid"
		job.mass = 4650.0
		job.truck_required = Truck.INDUSTRIAL
		job.bay_half = Vector2(1.57, 1.36)
		job.freight = "Machine skids"
		job.pickups = [Vector3(453, 0, -16), Vector3(465, 0, -16)]
		job.drops = [Vector3(463, 0, 2), Vector3(463, 0, 9)]
		job.numbers = ["M1", "M2"]
	elif id == 58:
		job.truck_required = Truck.COMPACT
		job.freight = "Store orders"
		job.pickups = [Vector3(461, 0, -12), Vector3(465, 0, -12)]
		job.drops = [Vector3(465, 0, 1.5), Vector3(465, 0, 6.5)]
		job.numbers = ["B1", "B2"]
	elif id == 59:
		job.pickups = [Vector3(434, 0, -22.5), Vector3(452, 0, -22.5)]
		job.drops = [Vector3(434, 2.59, 17.5), Vector3(452, 2.59, 17.5)]
		job.numbers = ["S1", "S2"]
	elif id == 60:
		job.pickups = [Vector3(465, 0, 1.5), Vector3(465, 0, 6.5)]
		job.drops = [Vector3(444, 0, 23), Vector3(444, 0, 20)]
		job.numbers = ["G1", "G2"]
		job.start = Vector3(465, 0.407, 12)
	if id in [33, 48, 60]:
		job.ordered = true
	if id in [25, 26, 31, 33, 42]:
		job.condition = Board.NIGHT_RAIN if id == 25 else Board.RAIN
	elif id in [44, 49]:
		job.condition = Board.NIGHT
	job.merge({"id": "story_%02d" % id, "mission": id, "revision": REVISION,
		"name": row[0], "brief": row[3], "kind": row[2], "handling": handling.duplicate(true)}, true)
	_work_order(job, id)
	job.profile = truck_for(job)
	Economy.price_offer(job)
	job.target = minf(job.deadline, job.target * handling.get("target_scale", 1.0))
	if job.has("damage_speed"):
		job.damage_speed *= handling.get("damage_scale", 1.0)
	if handling.get("clearance", 0.0) > 0:
		job.bay_half = job.get("bay_half", Contracts.TRAILER_BAY_HALF if job.get("dock_check_in", false) else Vector2(1.32, 1.1)) - Vector2.ONE * handling.clearance
	if id == 1:
		job.rate = 150
		job.loss = 0
		job.grade_bonus = [0, 0, 0, 0]
	return job


## Each pair is a local pickup and delivery. Keep the order consistent on labels and the board.
static func _route(job: Dictionary, pairs: Array, numbers: Array) -> void:
	job.pickups = []
	job.drops = []
	job.numbers = numbers
	var origin := Vector3.RIGHT * float(Board.Venues.SITES[job.venue].x)
	for pair: Array in pairs:
		job.pickups.append(origin + Vector3(pair[0], 0, pair[1]))
		job.drops.append(origin + Vector3(pair[2], 0, pair[3]))


static func _work_order(job: Dictionary, id: int) -> void:
	match id:
		13:
			_route(job, [[-7.15, -10, -2.1, 12.4], [7.15, -10, 2.1, 12.4],
				[-2.1, -8.6, -2.1, 9.0], [2.1, -8.6, 2.1, 9.0]], ["A1", "B1", "A2", "B2"])
			job.brief = "Two pickups. Fill the rear spaces at A and B before blocking the turn."
			job.skill_goal = "Fill both rear spaces first"
			job.rear_first = true
		14:
			_route(job, [[-5.4, 9.7, -4.8, -12.2], [-7.2, -12.2, -7.5, 9.7]],
				["A1", "V2"])
			job.freight = "Produce and returns"
			job.cargo = ["produce", "crates"]
			job.masses = [420.0, 180.0]
			job.mass = 420.0
			job.ordered = true
			job.brief = "Deliver the produce to A1. Bring the empty crates back to V2."
			job.skill_goal = "Two gentle landings"
		15:
			job.bay_half = Vector2(0.76, 0.68)
			job.skill_goal = "Centre both stillages"
			job.precision = true
		20, 50:
			job.skill_goal = "Every glass load set down gently"
			if id == 50:
				job.bay_half = Vector2(0.93, 0.82)
				job.damage_speed = 0.82
		22:
			_route(job, [[-5.4, 9.7, -4.8, -12.2], [5.4, 9.7, 4.8, -12.2],
				[-7.5, 9.7, -7.2, -12.2], [7.5, 9.7, 7.2, -12.2]], ["A1", "C1", "A2", "C2"])
			job.ordered = true
			job.brief = "Alternate coolers A and C. Each door needs two deliveries."
			job.interval = 100
		24:
			_route(job, [[2.5, -8.1, 2.4, 9.6], [0, 9.6, 0, -8.1]], ["OUT", "IN"])
			job.brief = "Bring chilled stock out, then return the second load through the airlock."
			job.ordered = true
			job.interval = 115
		29:
			_route(job, [[7.8, 12.5, 7.8, -12.5], [10.7, -12.5, 10.7, 12.5]],
				["E1", "G2"])
			job.cargo = ["crates", "glass"]
			job.freight = "Cases and glass"
			job.mass = 545.0
			job.masses = [195.0, 545.0]
			job.brief = "Feed the line at E1. Return with the bottled glass for G2."
			job.ordered = true
			job.interval = 105
		37, 54:
			_route(job, [[-12, -19.5, -12, 16], [10, -19.5, 10, 16],
				[4.5, -19.5, 4.5, 16]], ["L1", "L2", "L3"])
			job.centres = [0.60, 0.90, 1.20]
			job.masses = [6900.0, 5400.0, 4300.0] if id == 37 else [4650.0, 4450.0, 4200.0]
			job.mass = job.masses[0]
			job.load_centre = job.centres[0]
			job.brief = "Check the centre on each load. Keep the long one low around the shed."
			if id == 54:
				job.ordered = true
				job.interval = 140
			else:
				job.skill_goal = "Three gentle landings"
		39:
			job.displaced = job.drops[0]
			job.brief = "Clear the plain casting from the first bay. Restage the numbered pieces."
			job.skill_goal = "No drops or hard contacts"
			job.clean_run = true
		47:
			job.interval = 95
			job.bay_half = Vector2(0.88, 0.82)
		48:
			_route(job, [[1.5, 9.7, 1.2, -12.2], [-5.4, 9.7, -4.8, -12.2],
				[5.4, 9.7, 4.8, -12.2]], ["B1", "A2", "C3"])
			job.batch_labels = ["MON", "TUE", "WED"]
			job.brief = "Monday’s produce goes first. Then Tuesday and Wednesday."
			job.interval = 110
		49:
			job.interval = 165
			job.ordered = true
		51:
			job.spill = Vector3(150, 0, 0)
			job.spill_width = 7.7
			job.start = Vector3(143, 0.407, 4.0)
			job.brief = "The centre lane is closed. Take the bundles around the west side."
			job.skill_goal = "No drops or hard contacts"
			job.clean_run = true
	if job.has("interval"):
		job.interval = ceili(job.interval * job.handling.get("target_scale", 1.0))
		job.skill_goal = "One load every %d s from the start" % job.interval
	if job.has("skill_goal"):
		job.skill_pay = 60 if id <= 22 else 125


static func truck_for(job: Dictionary) -> int:
	for truck: int in [Truck.STARTER, Truck.COMPACT, Truck.COUNTERBALANCE, Truck.STAND_UP,
			Truck.REACH, Truck.PNEUMATIC, Truck.ROUGH_NIMBLE, Truck.ROUGH_HEAVY, Truck.INDUSTRIAL, Truck.HANDLER]:
		if Contracts.equipment_requirement(job, truck).is_empty():
			return truck
	return -1


## The second truck takes over after the first part has been saved.
static func handover(first: Dictionary) -> Dictionary:
	var id: int = first.mission
	if id not in [44, 58]:
		return {}
	var second := mission(59 if id == 44 else 58, first.handling)
	second.mission = id
	second.id = first.id + "_second"
	second.name = first.name + " · Part 2"
	if id == 44:
		second.brief = "Rail shed clear. Take the Handler and stack the empties."
		second.condition = Board.NIGHT
	else:
		second.brief = "Switch to the Reach. Lift the last order off the staging stand."
		second.pickups = [Vector3(461, 1.5, -12)]
		second.drops = [Vector3(465, 0, 6.5)]
		second.numbers = ["B2"]
		second.truck_required = Truck.REACH
		second.profile = Truck.REACH
		second.kind = "Stacking"
	Economy.price_offer(second)
	second.target = minf(second.deadline, second.target * first.handling.get("target_scale", 1.0))
	return second
