extends Node3D

signal notice_posted(kind: Notice)
signal load_added(index: int)
## The truck came close enough to the misplaced load to see it.
signal load_found(index: int)

const Truck := preload("res://scripts/truck.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Kit := preload("res://art/kit/service_kit.gd")
const ReceivingShell := preload("res://art/kit/receiving_shell.gd")
const Pallet := preload("res://scripts/pallet.gd")
const PALLET_SCENE := preload("res://scenes/pallet.tscn")
const Venues := preload("res://scripts/venue_catalogue.gd")
const Contracts := preload("res://scripts/contracts.gd")
const TransferApron := preload("res://art/kit/transfer_apron.gd")
const Yard := preload("res://scripts/workyard.gd")
const Economy := preload("res://scripts/career_economy.gd")
const Holt := preload("res://scripts/holt.gd")
const JobBoard := preload("res://scripts/job_board.gd")
const AisleBlock := preload("res://scripts/aisle_block.gd")
const SafetyWalk := preload("res://scripts/safety_walk.gd")
const DEADLINE := Contracts.RECEIVING.deadline
const DROPS := Contracts.RECEIVING.drops

enum LoadStatus { WAITING, ACCEPTED, LOST }
## RADIO is a call from Dispatch, shown with its own look.
enum Notice { GOOD, WARNING, LOSS, INFO, RADIO }

const NOTICE_TIME: Array[float] = [2.6, 1.6, 3.0, 6.0, 6.0]
# Rush add-on: offered once about half the loads are delivered. Overtime pays a quarter over the load rate.
const RUSH_TIME := 180.0
const RUSH_WAIT := 40.0
const RUSH_PAY := 1.25
const FRAGILE_DELAY := 1.0
# Misplaced pallet: the load shows as found within FOUND_NEAR metres of the truck, or within
# FOUND_SEEN with a clear line of sight.
const FOUND_NEAR := 5.0
const FOUND_SEEN := 7.0
# Bodies that keep a rush load from appearing on its pickup: the truck, loads and loose props.
const SPAWN_MASK := 30
# Blocked aisle: the aisle stays open while the truck centre is this close to the block, in metres,
# so it never closes on the truck or its forks. Loads keep it open within LOAD_CLEAR.
const TRUCK_CLEAR := 2.8
const LOAD_CLEAR := 1.0
# Warnings wait this long after the last one, so a scrape along a rack shows one notice.
const WARNING_GAP := 4.0
const WARNINGS := {"rack": "Watch the rack", "post": "Watch the post", "traffic": "Watch the traffic"}
# Clean set-down: peak support impulse per kg while landing and slide after touching down, in metres.
const CLEAN_IMPACT := 0.50
const CLEAN_SLIDE := 0.05
# Tight fit: a bay with less than this spare on a side, with the load within this of centre.
const TIGHT_SLACK := 0.55
const TIGHT_CENTRE := 0.07

var partner: Node
var quote: Dictionary
var contract := Contracts.RECEIVING
var loads: Array[Pallet] = []
var delivered := 0
var invoice: Dictionary = {}
## Hard contacts this shift, counted once per warning gap like the notices.
var contacts := 0
var incident := ""
var missing_freight := false
var _issues: Array[String] = []
var _tags: Array[String] = []
var _consumed: Dictionary = {}
var _focus := -1
# Updated with the objective so the marker follows the same load.
var objective_load := -1
var delivering := false
var obstruction_prompt := ""
var _edge: MeshInstance3D
## Truck wear points from hard contacts this shift. Each warning gap counts its hardest contact.
var wear := 0
## Loads that left the forks and touched down outside their bay, even if picked up again.
var drops := 0
## The offer as quoted. The shift's contract gets a copy with the rush load once it is taken.
var base_contract: Dictionary
var rush_index := -1
var _rush_state := ""
var _rush_left := 0.0
var _fragile_told := false
var _misplaced_told := false
## The misplaced load has been seen from close up.
var misplaced_found := false
## The accepted rush load is held out of the world until its pickup is clear.
var rush_held := false
## The block across the closed aisle once a Blocked aisle event has closed it.
var aisle_block: StaticBody3D
## The inspector's walk in a Safety walk event, or null.
var safety_walk: SafetyWalk
var _status: Array[LoadStatus] = []
var _settled: Array[float] = []
var _stamped: Array[bool] = []
var _written_off: Array[String] = []
var _carried: Array[bool] = []
var _on_forks: Array[bool] = []
var _dropped: Array[bool] = []
var _notices: Array[Dictionary] = []
var _notice_left := 0.0
var _clock := 0.0
var _shift_time := 0.0
var _last_warning := -INF
var _last_contact := -INF
var _contact_wear := 0


func load_count() -> int:
	return contract.pickups.size()


func event() -> Dictionary:
	return JobBoard.event_of(base_contract if not base_contract.is_empty() else contract)


## The load marked fragile on arrival, or -1.
func fragile_load() -> int:
	var found := event()
	return int(found.load) if found.get("id") == "fragile" else -1


## The load that starts away from its marked pickup, or -1.
func misplaced_load() -> int:
	var found := event()
	return int(found.load) if found.get("id") == "misplaced" else -1


## Where a load starts: its marked pickup, or the wrong spot for a misplaced load.
func start_at(index: int) -> Vector3:
	return event().at if index == misplaced_load() else contract.pickups[index]


func aisle_closed() -> bool:
	return aisle_block != null


## A rush load is waiting for an answer.
func rush_pending() -> bool:
	return _rush_state == "offered"


func rush_seconds() -> float:
	return _rush_left


func rush_rate() -> int:
	return maxi(int(contract.rate) + 10, roundi(contract.rate * RUSH_PAY / 10.0) * 10)


## Takes or turns down the waiting rush load. Declining costs nothing.
func answer_rush(accept: bool) -> bool:
	if not rush_pending():
		return false
	if not accept:
		_rush_state = "declined"
		_post(Notice.RADIO, "No problem, another crew has it.")
		return true
	var rush := event()
	contract = base_contract.duplicate(true)
	contract.pickups.append(rush.pickup)
	contract.drops.append(rush.drop)
	contract.numbers.append(rush.number)
	contract.deadline += RUSH_TIME
	if contract.has("target"):
		var extra := Economy.estimated_seconds(contract) - Economy.estimated_seconds(base_contract)
		contract.target = minf(contract.target + ceilf(extra * Economy.TARGET_SCALE / 5.0) * 5.0,
			floorf(contract.deadline * (1.0 - Economy.TARGET_DEADLINE_MARGIN) / 5.0) * 5.0)
	rush_index = load_count() - 1
	_rush_state = "accepted"
	_spawn_load(rush_index, true)
	if not _spot_clear(rush_index):
		_hold_load(loads[rush_index], true)
	_post(Notice.RADIO, "Load %d added, %d more minutes." % [rush_index + 1, roundi(RUSH_TIME / 60.0)])
	load_added.emit(rush_index)
	return true


## Hides a load and takes it out of collisions, or puts it back.
func _hold_load(load: Pallet, hold: bool) -> void:
	rush_held = hold
	load.visible = not hold
	load.collision_layer = 0 if hold else 4
	load.collision_mask = 0 if hold else 31
	Delivery.reset_body(load, start_at(loads.find(load)) + Vector3.UP * 0.002, hold)


## True when nothing but the floor and fixed scenery is where the load would start.
func _spot_clear(index: int) -> bool:
	var load := loads[index]
	var box := BoxShape3D.new()
	var footprint := load.load_footprint()
	box.size = Vector3(footprint.x + 0.3, 2.4, footprint.y + 0.3)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(Basis.IDENTITY, start_at(index) + Vector3.UP * 1.25)
	query.collision_mask = SPAWN_MASK
	query.exclude = [load.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Loads delivered from the offer as quoted, leaving out the rush load.
func base_delivered() -> int:
	return delivered - (1 if rush_index >= 0 and _status[rush_index] == LoadStatus.ACCEPTED else 0)


## Every load from the offer as quoted is delivered. A rush load only adds overtime.
func base_complete() -> bool:
	if partner != null and partner.delivered < partner.plan.size():
		return false
	return base_delivered() == (base_contract.pickups.size() if rush_index >= 0 else load_count())


func _pay_for(index: int) -> int:
	return rush_rate() if index == rush_index else int(contract.rate)


func prepare(active: bool) -> void:
	base_contract = contract
	for index: int in load_count():
		_spawn_load(index, active)
	if event().get("id") == "safety":
		safety_walk = SafetyWalk.new(event())
		add_child(safety_walk)


func _spawn_load(index: int, active: bool) -> void:
	var load := PALLET_SCENE.instantiate() as Pallet
	load.name = "Load%d" % (index + 1)
	load.contract_stock = true
	load.steel_stillage = contract.get("steel", contract.get("shop", false))
	load.timber_bundle = contract.get("timber", false)
	load.cargo_kind = contract.get("cargo_kind", "")
	load.load_centre = contract.get("load_centre", 0.80)
	if contract.has("centres"):
		load.load_centre = contract.centres[index]
	if contract.has("cargo"):
		load.cargo_kind = contract.cargo[index]
	load.narrow_slots = contract.has("fork_fit")
	load.damage_speed = contract.get("damage_speed", load.damage_speed)
	if fragile_load() == index:
		load.damage_speed = minf(load.damage_speed, JobBoard.FRAGILE_DAMAGE_SPEED)
	load.freeze = true
	load.mass = contract.masses[index] if contract.has("masses") else contract.mass
	load.cargo_colour = contract.get("cargo_colour", Kit.INK_LIGHT if load.steel_stillage else Kit.CARTON)
	if fragile_load() == index:
		load.cargo_colour = load.cargo_colour.lerp(Color("8ea7a8"), 0.55)
	add_child(load)
	Delivery.reset_body(load, start_at(index) + Vector3.UP * 0.002, not active)
	_label_load(load, index)
	loads.append(load)
	_status.append(LoadStatus.WAITING)
	_issues.append("")
	_tags.append("")
	_settled.append(0.0)
	_stamped.append(false)
	_carried.append(false)
	_on_forks.append(false)
	_dropped.append(false)


func _label_load(load: Pallet, index: int) -> void:
	for side: float in [-1.0, 1.0]:
		var caption := str(index + 1)
		if contract.has("centres"):
			caption += "  %d kg\n%.2f m" % [load.mass, load.load_centre]
		if contract.has("batch_labels"):
			caption += "  " + contract.batch_labels[index]
		var tag := Kit.label(caption, 0.14 if caption.length() > 2 else 0.22, Kit.IVORY, false, true, false)
		tag.outline_modulate = Kit.INK
		tag.position = Vector3(0.21, 0.49, side * 0.41)
		if load.cargo_kind == "container":
			tag.position = Vector3(1.76, 1.5, side * 1.24)
			tag.pixel_size *= 2.0
		elif load.cargo_kind in Pallet.INDUSTRIAL:
			tag.position = Vector3(0.21, 0.62, side * load.load_footprint().y * 0.50)
			if contract.has("centres"):
				tag.position.z += 0.80 - load.load_centre
		tag.rotation.y = 0.0 if side > 0.0 else PI
		load.add_child(tag)


func wake_near(at: Vector3) -> void:
	for load: Pallet in loads:
		if load.sleeping and load.global_position.distance_squared_to(at) < 9.0:
			load.sleeping = false


func advance(mast: Node3D, delta: float, elapsed: float) -> String:
	_clock += delta
	_shift_time = elapsed
	_tick_notices(delta)
	_tick_events(delta, mast)
	_record_losses(elapsed)
	_update_deliveries(mast, delta)
	if partner != null and not partner.is_physics_processing() and partner.delivered < partner.plan.size():
		return "Holt lane stopped"
	if delivered == load_count():
		if not base_complete():
			return "Time is up" if elapsed >= contract.deadline else ""
		return "Both lanes clear" if partner != null else "Order complete"
	if delivered + _written_off.size() == load_count():
		return "No freight remaining"
	return "Time is up" if elapsed >= contract.deadline else ""


func _tick_events(delta: float, mast: Node3D) -> void:
	if fragile_load() >= 0 and not _fragile_told and _clock >= FRAGILE_DELAY:
		_fragile_told = true
		_post(Notice.RADIO, "Load %d is fragile. Go easy on it." % (fragile_load() + 1))
	if misplaced_load() >= 0 and not _misplaced_told and _clock >= FRAGILE_DELAY:
		_misplaced_told = true
		_post(Notice.RADIO, "Load %d isn't in its bay. Look around %s." % [misplaced_load() + 1, event().area])
	if misplaced_load() >= 0:
		_look_for_misplaced(mast.get_parent())
	if event().get("id") == "blocked" and aisle_block == null and delivered >= 1 and delivered < load_count() \
			and _block_clear(mast.get_parent().global_position):
		close_aisle()
	if safety_walk != null:
		var call := safety_walk.tick(delta, _clock, mast.get_parent())
		if not call.is_empty():
			_post(Notice.RADIO, call)
	var rush := event()
	if rush.get("id") != "rush":
		return
	if _rush_state.is_empty() and delivered >= ceili(load_count() * 0.5) and delivered < load_count():
		_rush_state = "offered"
		_rush_left = RUSH_WAIT
		notice_posted.emit(Notice.RADIO)
	elif rush_pending():
		_rush_left -= delta
		if _rush_left <= 0.0:
			answer_rush(false)
	if rush_held and _spot_clear(rush_index):
		_hold_load(loads[rush_index], false)


## Marks the misplaced load found once the truck is near it or can see it from a short way off.
func _look_for_misplaced(truck: Node3D) -> void:
	if misplaced_found or not _misplaced_told:
		return
	var index := misplaced_load()
	var load := loads[index]
	var distance := load.global_position.distance_to(truck.global_position)
	var found := distance <= FOUND_NEAR or load.tine_contact
	if not found and distance <= FOUND_SEEN:
		var eye := truck.global_position + Vector3.UP * 1.6
		var probe := PhysicsRayQueryParameters3D.create(eye, load.global_position + Vector3.UP * 0.5, 1)
		probe.exclude = [truck.get_rid(), load.get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(probe)
		found = hit.is_empty()
	if found:
		misplaced_found = true
		load_found.emit(index)


## Closes the event's aisle now. The shift only calls this once the truck and loads are clear of it.
func close_aisle() -> void:
	var block := event()
	if aisle_block != null or block.get("id") != "blocked":
		return
	aisle_block = AisleBlock.build(self, block)
	var cause := "A truck broke down in the %s aisle" if block.kind == "truck" else "There's a spill in the %s aisle"
	_post(Notice.RADIO, (cause + ". It's closed, use another aisle.") % block.aisle)


## True when neither the truck nor any load is in or next to the block's footprint.
func _block_clear(truck_at: Vector3) -> bool:
	var block := event()
	var half := Vector2(block.size.x * 0.5, block.size.y * 0.5)
	var inside := func(at: Vector3, margin: float) -> bool:
		return absf(at.x - block.at.x) < half.x + LOAD_CLEAR and absf(at.z - block.at.z) < half.y + margin
	if inside.call(truck_at, TRUCK_CLEAR):
		return false
	return not loads.any(func(load: Pallet) -> bool: return inside.call(load.global_position, LOAD_CLEAR))


func bay_half() -> Vector2:
	return contract.get("bay_half", Contracts.TRAILER_BAY_HALF if contract.get("dock_check_in", false) else Delivery.BAY_HALF)


## The operator at a production line takes accepted stock off the floor.
func consume_stock(index: int) -> bool:
	if index in _consumed or _status[index] != LoadStatus.ACCEPTED:
		return false
	_consumed[index] = true
	var load := loads[index]
	load.freeze = true
	load.collision_layer = 0
	load.collision_mask = 0
	load.hide()
	return true


func _update_deliveries(mast: Node3D, delta: float) -> void:
	var needs_stamp: bool = contract.get("dock_check_in", false)
	var half := bay_half()
	var previous_complete := true
	if _edge != null:
		_edge.hide()
	for index: int in load_count():
		if _status[index] == LoadStatus.LOST:
			continue
		if index in _consumed:
			previous_complete = true
			continue
		if loads[index].tine_contact:
			_carried[index] = true
		_track_drop(index, half)
		var ordered: bool = contract.get("ordered", false) and not previous_complete
		var bay: Vector3 = contract.drops[index]
		var reason := "Earlier load moved" if ordered else Delivery.issue(loads[index], mast, bay, half)
		_issues[index] = reason
		if not ordered and (loads[index].tine_contact or loads[index].container_locked):
			_focus = index
		if not reason.is_empty():
			_stamped[index] = false
			_settled[index] = 0.0
			if _status[index] == LoadStatus.ACCEPTED:
				_status[index] = LoadStatus.WAITING
				if _focus < 0 or _status[_focus] != LoadStatus.WAITING:
					_focus = index
				delivered -= 1
				_tags[index] = ""
				var detail := "Outside the lines" if reason.ends_with("edge") else reason
				_post(Notice.LOSS, "Bay %s · −%s" % [contract.numbers[index], Economy.money(_pay_for(index))], detail, index)
		elif _status[index] == LoadStatus.WAITING:
			_settled[index] += delta
			if _settled[index] >= Delivery.SETTLE_TIME and (not needs_stamp or _stamped[index]):
				_status[index] = LoadStatus.ACCEPTED
				delivered += 1
				_tags[index] = _quality_tag(index)
				_post(Notice.GOOD, "Load %d accepted · +%s" % [index + 1, Economy.money(_pay_for(index))],
					_tags[index], index)
		previous_complete = _status[index] == LoadStatus.ACCEPTED


func _track_drop(index: int, half: Vector2) -> void:
	var load := loads[index]
	# The pallet clears its touchdown point while it rides on the forks alone.
	if load.tine_contact and not load.landing_from.is_finite():
		_on_forks[index] = true
	elif _on_forks[index] and load.landing_from.is_finite():
		_on_forks[index] = false
		var bay: Vector3 = contract.drops[index]
		var at := load.landing_from - bay
		if (absf(at.x) > half.x or absf(at.z) > half.y or absf(at.y) > 0.25) and not _dropped[index]:
			_dropped[index] = true
			drops += 1
			if incident.is_empty():
				incident = "Dropped load %d" % (index + 1)


func next_stamp() -> int:
	if contract.get("dock_check_in", false):
		for index: int in load_count():
			if stamp_ready(index):
				return index
	return -1


func stamp_ready(index: int) -> bool:
	return index >= 0 and index < load_count() and _status[index] == LoadStatus.WAITING \
		and _settled[index] >= Delivery.SETTLE_TIME


func stamp(index: int) -> void:
	if contract.get("dock_check_in", false) and stamp_ready(index):
		_stamped[index] = true


func earned() -> int:
	return delivered * int(contract.rate) + overtime()


## Pay above the load rate for the rush load, once it is delivered.
func overtime() -> int:
	if rush_index < 0 or _status[rush_index] != LoadStatus.ACCEPTED:
		return 0
	return rush_rate() - int(contract.rate)


func notice() -> Dictionary:
	return _notices[0] if not _notices.is_empty() else {}


## Severity is the contact impulse over the warning threshold, 1.0 at it.
func warn(kind: String, severity := 1.0) -> void:
	if WARNINGS.has(kind):
		var points := Economy.contact_wear(severity)
		if _clock - _last_contact >= WARNING_GAP:
			contacts += 1
			if incident.is_empty():
				incident = "Hit " + ("traffic" if kind == "traffic" else "a " + kind)
			_last_contact = _clock
			_contact_wear = 0
		if points > _contact_wear:
			wear += points - _contact_wear
			_contact_wear = points
		_post(Notice.WARNING, WARNINGS[kind])


## A first-time hint, queued behind any other notice.
func hint(text: String) -> void:
	_post(Notice.INFO, text)


func _post(kind: Notice, text: String, tag := "", index := -1) -> void:
	# Replace a queued acceptance or reversal as soon as its load changes state.
	if index >= 0:
		for i: int in _notices.size():
			if _notices[i].get("index") == index:
				_notices.remove_at(i)
				if i == 0 and not _notices.is_empty():
					_notice_left = NOTICE_TIME[_notices[0].kind]
				break
	if kind == Notice.WARNING:
		if _clock - _last_warning < WARNING_GAP:
			return
		_last_warning = _clock
	if _notices.is_empty():
		_notice_left = NOTICE_TIME[kind]
	var entry := {"kind": kind, "text": text, "tag": tag, "index": index}
	if kind == Notice.LOSS and index >= 0:
		_notices.push_front(entry)
		_notice_left = NOTICE_TIME[kind]
	else:
		_notices.append(entry)
	notice_posted.emit(kind)


func _tick_notices(delta: float) -> void:
	if _notices.is_empty():
		return
	# Hurry the shown notice along when others are waiting.
	_notice_left -= delta * (2.0 if _notices.size() > 1 else 1.0)
	if _notice_left <= 0.0:
		_notices.pop_front()
		if not _notices.is_empty():
			_notice_left = NOTICE_TIME[_notices[0].kind]


func _quality_tag(index: int) -> String:
	if contract.has("interval"):
		return "On time" if _shift_time <= delivered * contract.interval else "Late arrival"
	if contract.get("rear_first", false):
		return "Rear bays first" if index < 2 or (_status[0] == LoadStatus.ACCEPTED and _status[1] == LoadStatus.ACCEPTED) else ""
	var load := loads[index]
	if not _carried[index] or load.cargo_kind == "container":
		return ""
	var bay: Vector3 = contract.drops[index]
	var half := bay_half()
	var local := load.load_footprint() * 0.5
	var extent := local if absf(load.global_basis.x.x) >= 0.70 else Vector2(local.y, local.x)
	# Spare room on each axis when centred, and how far the actual corners reach.
	var spare := half - extent
	var reach := Vector2.ZERO
	for x: float in [-local.x, local.x]:
		for z: float in [-local.y, local.y]:
			var corner := load.to_global(Vector3(x, 0, z)) - bay
			reach = Vector2(maxf(reach.x, absf(corner.x)), maxf(reach.y, absf(corner.z)))
	var narrow := minf(spare.x, spare.y) < TIGHT_SLACK or contract.has("fork_fit")
	if contract.has("skill_goal") and not contract.get("precision", false):
		narrow = false
	if narrow and reach.x - extent.x <= TIGHT_CENTRE and reach.y - extent.y <= TIGHT_CENTRE:
		return "Tight fit"
	var at := load.global_position
	if load.landing_impact <= CLEAN_IMPACT and load.landing_from.is_finite() \
			and Vector2(at.x - load.landing_from.x, at.z - load.landing_from.z).length() <= CLEAN_SLIDE:
		return "Clean set-down"
	return ""


func _record_losses(_elapsed: float) -> void:
	var in_yard: bool = contract.get("yard", false)
	var in_shop: bool = contract.get("shop", false)
	var in_timber: bool = contract.get("timber_yard", false)
	var centre_x := Contracts.SHOP_X if in_shop else (Yard.CENTRE if in_yard else 0.0)
	if in_timber:
		centre_x = Contracts.TIMBER_X
	for index: int in load_count():
		if _status[index] == LoadStatus.LOST:
			continue
		var load := loads[index]
		var at := load.position
		var outside := at.y < -0.50 or absf(at.x - centre_x) > 10.50 or absf(at.z) > 11.50
		if contract.has("venue"):
			outside = not Venues.contains_freight(contract.venue, at)
		elif not (in_yard or in_shop or in_timber):
			outside = not ReceivingShell.contains_freight(at)
		if not load.cargo_damaged and not outside:
			continue
		if _status[index] == LoadStatus.ACCEPTED:
			delivered -= 1
		_status[index] = LoadStatus.LOST
		if index != rush_index:
			missing_freight = true
		_tags[index] = ""
		var cause := "stock lost"
		if not outside:
			cause = "stillage damaged" if load.steel_stillage else "stock crushed"
			if load.timber_bundle:
				cause = "bundle damaged"
			elif load.cargo_kind == "glass" or contract.get("family", contract.id) == Contracts.GLASS_STOCK.id:
				cause = "glass damaged"
		_written_off.append("Load %d · %s" % [index + 1, cause])
		_post(Notice.LOSS, "Load %d written off" % (index + 1), "", index)


func _show_edge(index: int, edge: String) -> void:
	if _edge == null:
		_edge = MeshInstance3D.new()
		_edge.mesh = BoxMesh.new()
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.albedo_color = Color("FF7619")
		_edge.material_override = paint
		_edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_edge)
	var half := bay_half()
	_edge.position = contract.drops[index] + Vector3.UP * 0.03
	if edge in ["Left edge", "Right edge"]:
		_edge.position.x += half.x if edge == "Right edge" else -half.x
		_edge.scale = Vector3(0.07, 0.05, half.y * 2.0)
	else:
		_edge.position.z += half.y if edge == "Near edge" else -half.y
		_edge.scale = Vector3(half.x * 2.0, 0.05, 0.07)
	_edge.show()


## Keep the prompt through withdrawal even when the forks lose contact inside a pocket.
func _placement(truck: RigidBody3D) -> String:
	if _focus < 0 or _status[_focus] != LoadStatus.WAITING:
		return ""
	var load := loads[_focus]
	var bay: Vector3 = contract.drops[_focus]
	var gap := load.position - bay
	var half := bay_half()
	var issue := _issues[_focus]
	if absf(gap.x) > half.x or absf(gap.z) > half.y or issue == "Earlier load moved":
		return ""
	if issue.is_empty() or issue == "Settling":
		return "Settling · Bay " + str(contract.numbers[_focus])
	if not load.tine_contact and not load.container_locked and issue != "Back out" \
			and truck.position.distance_to(load.position) > 3.5:
		_focus = -1
		return ""
	if issue.ends_with("edge"):
		_show_edge(_focus, issue)
		issue = "Clear the orange line"
	return "%s · Bay %s" % [issue, contract.numbers[_focus]]


func objective(truck: RigidBody3D, elapsed: float) -> String:
	objective_load = -1
	delivering = false
	var action := _action(truck)
	if contract.has("interval") and delivered < load_count() and "Late arrival" not in _tags:
		var remaining := ceili((delivered + 1) * contract.interval - elapsed)
		action += " · Bonus %d s" % remaining if remaining > 0 else " · Late"
	return action


func _action(truck: RigidBody3D) -> String:
	if next_stamp() >= 0:
		return "Park at " + Venues.check_in_name(contract)
	if partner != null and delivered == load_count():
		return "Leave room for Wes"
	if not obstruction_prompt.is_empty():
		return obstruction_prompt
	var placing := _placement(truck)
	if not placing.is_empty():
		objective_load = _focus
		delivering = true
		return placing
	var nearest := -1
	var nearest_distance := INF
	var timber: bool = contract.get("timber_yard", false)
	var cedar: bool = not (contract.get("yard", false) or contract.get("shop", false) or timber or contract.has("venue"))
	var on_apron: bool = contract.get("rough_yard", false)
	for index: int in load_count():
		if _status[index] != LoadStatus.WAITING:
			continue
		var load := loads[index]
		var floor_y := ReceivingShell.freight_floor(load.position) if cedar else 0.0
		if on_apron and load.position.x >= TransferApron.WEST and load.position.x <= TransferApron.EAST \
				and load.position.z <= TransferApron.DECK_END:
			floor_y = TransferApron.DECK_HEIGHT * clampf(
				inverse_lerp(TransferApron.RAMP_START, TransferApron.DECK_START, load.position.z), 0.0, 1.0)
		if timber and load.tine_truck == truck:
			var at := load.global_position
			var probe := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.4, at + Vector3.DOWN * 1.0, 1)
			var hit := get_world_3d().direct_space_state.intersect_ray(probe)
			if not hit.is_empty():
				floor_y = hit.position.y
		if load.container_locked or (load.tine_truck == truck and load.position.y > floor_y + 0.07):
			objective_load = index
			delivering = true
			var objective_text := "Deliver to Bay " + str(contract.numbers[index])
			var bay: Vector3 = contract.drops[index]
			if load.cargo_kind == "container":
				return "Set down at " + str(contract.numbers[index])
			return objective_text + (" · %.2f m" % bay.y if bay.y > 0.0 and not on_apron else "")
		var distance := load.position.distance_squared_to(truck.position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = index
		if contract.get("ordered", false):
			break
	if nearest < 0:
		return ""
	objective_load = nearest
	if loads[nearest].cargo_kind == "container":
		return "Lock Container %d" % (nearest + 1)
	if contract.has("centres"):
		return "Load %d · %d kg · %.2f m centre" % [nearest + 1, loads[nearest].mass, loads[nearest].load_centre]
	if contract.has("batch_labels"):
		return "Pick up %s · Load %d" % [contract.batch_labels[nearest], nearest + 1]
	var pickup: Vector3 = contract.pickups[nearest]
	if pickup.y > 0.0 and loads[nearest].position.distance_to(pickup) < 0.20:
		if loads[nearest].steel_stillage:
			return "Pick up Stillage %d · %.2f m stand" % [nearest + 1, pickup.y]
		return "Pick up Load %d · %.2f m shelf" % [nearest + 1, pickup.y]
	return "Pick up Load %d" % (nearest + 1)


## Holt is Holt Lifting's clean loads and finish time on a two-crew shift, or empty.
func settle(reason: String, elapsed: float, mast: Node3D, holt := {}) -> void:
	_record_losses(elapsed)
	_update_deliveries(mast, 0.0)
	var labour := delivered * int(contract.rate)
	# Grades and standing go by the offer as quoted, with the time a taken rush load added.
	# A delivered rush load only adds its load and overtime.
	var terms := contract
	var total := load_count()
	if rush_index >= 0:
		terms = base_contract.duplicate()
		terms.deadline = contract.deadline
		if contract.has("target"):
			terms.target = contract.target
		total = base_contract.pickups.size() + (1 if _status[rush_index] == LoadStatus.ACCEPTED else 0)
	var stars := Economy.grade(terms, base_delivered(), drops, elapsed, contacts)
	if partner != null and not base_complete():
		stars = 0
	var bonus := Economy.shift_bonus(terms, stars, elapsed)
	var extra := _event_invoice()
	var event_pay: int = extra.get("event_pay", 0)
	var turn_credit := 0
	if base_complete() and _written_off.is_empty():
		if contract.get("dock_check_in", false) and mast.get_parent().profile_index == Truck.STAND_UP:
			turn_credit = 90 if not quote.is_empty() else Contracts.DOCK_TURN_CREDIT
	var charges := _written_off.size() * int(contract.loss)
	var crew := ""
	var crew_bonus := 0
	if partner != null:
		crew = "Both lanes clear" if base_complete() else "Incomplete"
		crew_bonus = int(contract.get("crew_bonus", 0)) if base_complete() else 0
	elif contract.get("two_crew", false):
		crew = Holt.result(delivered, elapsed, int(holt.get("loads", 0)), float(holt.get("time", 0.0)))
		crew_bonus = int(contract.get("crew_bonus", 0)) if crew == Holt.WON else 0
	var premium := Economy.condition_pay(terms, delivered)
	invoice = {
		"reason": reason, "delivered": delivered, "total": total, "labour": labour,
		"bonus": bonus, "charges": charges, "net": labour + bonus + turn_credit + crew_bonus + event_pay + premium - charges,
		"losses": _written_off.duplicate(), "wear": wear,
	}
	if "Tight fit" in _tags:
		invoice.best_move = "Tight fit"
	elif "Clean set-down" in _tags:
		invoice.best_move = "Clean set-down"
	if not incident.is_empty():
		invoice.incident = incident
	if premium > 0:
		invoice.condition_pay = premium
	if not crew.is_empty():
		invoice.merge({"crew": crew, "crew_bonus": crew_bonus, "holt_loads": int(holt.get("loads", 0))})
	invoice.merge(extra)
	if Economy.graded(terms):
		invoice.merge({"stars": stars, "time": elapsed, "target": terms.target})
	if not quote.is_empty():
		invoice.merge(Economy.settlement(terms, quote, delivered, bonus, turn_credit, charges, crew_bonus, event_pay), true)
	if turn_credit > 0:
		invoice["turn_credit"] = turn_credit
	for load: Pallet in loads:
		load.freeze = true


## The shift event's own invoice line: a label, pay added and a note. Empty when it never came up.
func _event_invoice() -> Dictionary:
	if contract.has("skill_goal"):
		var earned_skill := base_complete()
		if contract.get("clean_run", false):
			earned_skill = earned_skill and drops == 0 and contacts == 0
		else:
			var wanted := "Clean set-down"
			if contract.has("interval"):
				wanted = "On time"
			elif contract.get("rear_first", false):
				wanted = "Rear bays first"
			elif contract.get("precision", false):
				wanted = "Tight fit"
			earned_skill = earned_skill and _tags.count(wanted) == load_count()
		return {"event_label": contract.skill_goal, "event_pay": contract.skill_pay if earned_skill else 0,
			"event_note": "Earned" if earned_skill else "Missed"}
	var found := event()
	match found.get("id", ""):
		"rush":
			if rush_index >= 0:
				if _status[rush_index] == LoadStatus.ACCEPTED:
					return {"event_label": "Rush load overtime", "event_pay": overtime(), "event_note": ""}
				return {"event_label": "Rush load", "event_pay": 0, "event_note": "Not delivered"}
			if _rush_state == "declined":
				return {"event_label": "Rush load", "event_pay": 0, "event_note": "Declined"}
		"fragile":
			if _fragile_told:
				var index := fragile_load()
				var note := "Load %d not delivered" % (index + 1)
				if _status[index] == LoadStatus.ACCEPTED:
					note = "Load %d delivered intact" % (index + 1)
				elif _status[index] == LoadStatus.LOST:
					note = "Load %d written off" % (index + 1)
				return {"event_label": "Fragile load", "event_pay": 0, "event_note": note}
		"blocked":
			if aisle_block != null:
				return {"event_label": "Blocked aisle", "event_pay": 0, "event_note": "Worked around it"}
		"misplaced":
			if _misplaced_told:
				var index := misplaced_load()
				var note := "Load %d found" % (index + 1) if _status[index] == LoadStatus.ACCEPTED \
					else "Load %d not delivered" % (index + 1)
				return {"event_label": "Misplaced pallet", "event_pay": 0, "event_note": note}
		"safety":
			if safety_walk != null and safety_walk.state != "":
				if safety_walk.incidents > 0:
					var count := "%d incident%s" % [safety_walk.incidents, "" if safety_walk.incidents == 1 else "s"]
					return {"event_label": "Safety walk fines", "event_pay": -safety_walk.fines(), "event_note": count}
				return {"event_label": "Safety walk credit", "event_pay": SafetyWalk.CREDIT, "event_note": "Clean walk"}
	return {}


## A settled stop contains only poses and bookkeeping. Never reload a moving load on live tines.
func progress(truck: RigidBody3D, elapsed: float) -> Dictionary:
	var poses := []
	for load: Pallet in loads:
		if load.tine_contact or load.container_locked or load.linear_velocity.length() > 0.15 \
				or load.angular_velocity.length() > 0.15 or load.cargo_damaged:
			return {}
		poses.append(load.global_transform)
	return {"poses": poses, "truck": truck.global_transform, "elapsed": elapsed,
		"status": _status.duplicate(), "settled": _settled.duplicate(), "stamped": _stamped.duplicate(),
		"tags": _tags.duplicate(), "consumed": _consumed.duplicate(), "wear": wear, "contacts": contacts,
		"drops": drops, "incident": incident}


func restore_progress(point: Dictionary) -> void:
	_status.assign(point.status)
	_settled.assign(point.settled)
	_stamped.assign(point.stamped)
	_tags.assign(point.tags)
	contacts = point.contacts
	wear = point.wear
	drops = point.drops
	incident = point.incident
	delivered = _status.count(LoadStatus.ACCEPTED)
	for index: int in loads.size():
		loads[index].global_transform = point.poses[index]
		loads[index].reset_physics_interpolation()
		if point.consumed.has(index):
			consume_stock(index)
