extends SceneTree

const Shift := preload("res://scripts/paid_shift.gd")
const HUD := preload("res://scripts/job_hud.gd")

class Forks extends Node3D:
	var clear := false

	func pallet_is_clear(_pallet: RigidBody3D) -> bool:
		return clear


var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		failures += 1


func run() -> void:
	var truck := RigidBody3D.new()
	root.add_child(truck)
	var mast := Forks.new()
	truck.add_child(mast)
	var shift := Shift.new()
	root.add_child(shift)
	shift.contract = shift.contract.duplicate(true)
	shift.contract.merge({"terms": 1, "target": 180.0, "grade_bonus": [0, 0, 20, 60]}, true)
	shift.prepare(false)
	var hud := HUD.new()
	root.add_child(hud)
	hud.show_shift(540.0, "Pickup", 0, 5, HUD.Status.ACTIVE, false, {}, shift.contract, 0)
	check("2:00" in hud._clock.text, "The target counts down separately from the deadline")
	var load := shift.loads[0]
	var bay: Vector3 = shift.contract.drops[0]
	truck.position = bay + Vector3.BACK * 2.0
	load.tine_contact = true
	load.position = bay + Vector3.RIGHT
	shift.advance(mast, 0.1, 0.1)
	check("orange" in shift.objective(truck, 0.1) and shift._edge.visible, "Overhang marks the edge")
	load.position = bay
	load.tine_contact = false
	load.landing_from = bay
	shift.advance(mast, 0.1, 0.2)
	check("Back out" in shift.objective(truck, 0.2) and not shift._edge.visible, "Withdraw prompt")
	mast.clear = true
	shift.advance(mast, 0.1, 0.3)
	check("Settling" in shift.objective(truck, 0.3), "Wait through settling")
	shift.advance(mast, 0.3, 0.6)
	shift.warn("rack")
	shift.warn("post")
	check(shift.contacts == 1 and shift.incident == "Hit a rack", "First incident persists")
	hud.show_shift(599.4, "Pickup", 1, 5, HUD.Status.ACTIVE, false, {}, shift.contract, 80, shift.incident)
	check(shift.incident in hud._clock.text, "Show a grade change during the delivery notice")
	load.position += Vector3.RIGHT
	shift.advance(mast, 0.1, 0.7)
	check(shift.earned() == 0 and shift.notice().kind == Shift.Notice.LOSS, "Reversal reported")
	for index: int in shift.load_count():
		shift.loads[index].position = shift.contract.drops[index]
	shift.advance(mast, 0.5, 1.2)
	shift.settle("Order complete", 1.2, mast)
	check(shift.earned() == 400 and shift.invoice.stars == 1, "Single payment after reacceptance")
	check(shift.invoice.get("best_move") == "Clean set-down" and shift.invoice.get("incident") == shift.incident,
		"Receipt includes the best move and grade explanation")
	print("Placement feedback failures: ", failures)
	quit(mini(1, failures))
