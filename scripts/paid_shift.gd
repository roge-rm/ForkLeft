extends Node3D

const Delivery := preload("res://scripts/delivery.gd")
const Kit := preload("res://art/kit/service_kit.gd")
const ReceivingShell := preload("res://art/kit/receiving_shell.gd")
const Pallet := preload("res://scripts/pallet.gd")
const PALLET_SCENE := preload("res://scenes/pallet.tscn")
const Contracts := preload("res://scripts/contracts.gd")
const Yard := preload("res://scripts/workyard.gd")
const DEADLINE := Contracts.RECEIVING.deadline
const DROPS := Contracts.RECEIVING.drops

enum LoadStatus { WAITING, ACCEPTED, LOST }

var contract := Contracts.RECEIVING
var loads: Array[Pallet] = []
var delivered := 0
var invoice: Dictionary = {}
var _status: Array[LoadStatus] = []
var _settled: Array[float] = []
var _written_off: Array[String] = []
var _notice := ""
var _notice_until := 0.0


func load_count() -> int:
	return contract.pickups.size()


func prepare(active: bool) -> void:
	for index: int in load_count():
		var load := PALLET_SCENE.instantiate() as Pallet
		load.name = "Load%d" % (index + 1)
		load.contract_stock = true
		load.steel_stillage = contract.get("shop", false)
		load.freeze = true
		load.mass = contract.mass
		load.cargo_colour = contract.get("cargo_colour", Kit.INK_LIGHT if load.steel_stillage else Kit.CARTON)
		add_child(load)
		Delivery.reset_body(load, contract.pickups[index] + Vector3.UP * 0.002, not active)
		_label_load(load, index)
		loads.append(load)
		_status.append(LoadStatus.WAITING)
		_settled.append(0.0)


func _label_load(load: Pallet, index: int) -> void:
	for side: float in [-1.0, 1.0]:
		var tag := Kit.label(str(index + 1), 0.22, Kit.IVORY, false, true, false)
		tag.outline_modulate = Kit.INK
		tag.position = Vector3(0.21, 0.49, side * 0.41)
		tag.rotation.y = 0.0 if side > 0.0 else PI
		load.add_child(tag)


func wake_near(at: Vector3) -> void:
	for load: Pallet in loads:
		if load.sleeping and load.global_position.distance_squared_to(at) < 9.0:
			load.sleeping = false


func advance(mast: Node3D, delta: float, elapsed: float) -> String:
	_record_losses(elapsed)
	_update_deliveries(mast, delta)
	if delivered == load_count():
		return "Order complete"
	if delivered + _written_off.size() == load_count():
		return "No freight remaining"
	return "Time is up" if elapsed >= contract.deadline else ""


func _update_deliveries(mast: Node3D, delta: float) -> void:
	for index: int in load_count():
		if _status[index] == LoadStatus.LOST:
			continue
		if not Delivery.is_ready(loads[index], mast, contract.drops[index]):
			_settled[index] = 0.0
			if _status[index] == LoadStatus.ACCEPTED:
				_status[index] = LoadStatus.WAITING
				delivered -= 1
		elif _status[index] == LoadStatus.WAITING:
			_settled[index] += delta
			if _settled[index] >= Delivery.SETTLE_TIME:
				_status[index] = LoadStatus.ACCEPTED
				delivered += 1


func _record_losses(elapsed: float) -> void:
	var in_yard: bool = contract.get("yard", false)
	var in_shop: bool = contract.get("shop", false)
	var centre_x := Contracts.SHOP_X if in_shop else (Yard.CENTRE if in_yard else 0.0)
	for index: int in load_count():
		if _status[index] == LoadStatus.LOST:
			continue
		var load := loads[index]
		var beyond_end := absf(load.position.z) > 11.50
		if not in_yard and not in_shop and ReceivingShell.in_dock_apron(load.position):
			beyond_end = false
		var outside := load.position.y < -0.50 or absf(load.position.x - centre_x) > 10.50 or beyond_end
		if not load.cargo_damaged and not outside:
			continue
		if _status[index] == LoadStatus.ACCEPTED:
			delivered -= 1
		_status[index] = LoadStatus.LOST
		var cause := "stock lost" if outside else ("stillage damaged" if in_shop else "stock crushed")
		_written_off.append("Load %d · %s" % [index + 1, cause])
		_notice = "Load %d written off" % (index + 1)
		_notice_until = elapsed + 3.0


func objective(truck: RigidBody3D, elapsed: float) -> String:
	if elapsed < _notice_until:
		return _notice
	var nearest := -1
	var nearest_distance := INF
	for index: int in load_count():
		if _status[index] != LoadStatus.WAITING:
			continue
		var load := loads[index]
		if load.tine_truck == truck and load.position.y > 0.07:
			var objective_text := "Deliver to Bay " + str(contract.numbers[index])
			var bay: Vector3 = contract.drops[index]
			return objective_text + (" · %.2f m shelf" % bay.y if bay.y > 0.0 else "")
		var distance := load.position.distance_squared_to(truck.position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = index
	if nearest < 0:
		return ""
	var pickup: Vector3 = contract.pickups[nearest]
	if pickup.y > 0.0 and loads[nearest].position.distance_to(pickup) < 0.20:
		if contract.get("shop", false):
			return "Pick up Stillage %d · %.2f m stand" % [nearest + 1, pickup.y]
		return "Pick up Load %d · %.2f m shelf" % [nearest + 1, pickup.y]
	return "Pick up Load %d" % (nearest + 1)


func settle(reason: String, elapsed: float, mast: Node3D) -> void:
	_record_losses(elapsed)
	_update_deliveries(mast, 0.0)
	var labour := delivered * int(contract.rate)
	var bonus := 0
	if delivered == load_count() and _written_off.is_empty():
		var minutes_saved := floori(maxf(0.0, contract.deadline - elapsed + 0.00001) / 60.0)
		bonus = mini(minutes_saved * int(contract.bonus_rate), contract.bonus_cap)
	var charges := _written_off.size() * int(contract.loss)
	invoice = {
		"reason": reason, "delivered": delivered, "total": load_count(), "labour": labour,
		"bonus": bonus, "charges": charges, "net": labour + bonus - charges,
		"losses": _written_off.duplicate(),
	}
	for load: Pallet in loads:
		load.freeze = true
