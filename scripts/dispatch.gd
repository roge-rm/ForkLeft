extends Node3D

const Pallet := preload("res://scripts/pallet.gd")
const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const Delivery := preload("res://scripts/delivery.gd")
const Yard := preload("res://scripts/workyard.gd")
const Rival := preload("res://scripts/rival.gd")
const Truck := preload("res://scripts/truck.gd")
const JobHUD := preload("res://scripts/job_hud.gd")
const BEST_PATH := "user://best_times.cfg"
const OPTIONS_PATH := "user://options.cfg"
const START := Vector3(0, 0.407, 5)
const BAY_HALF := Delivery.BAY_HALF
const SETTLE_TIME := Delivery.SETTLE_TIME
const JOBS: Array[Dictionary] = [
	{
		"id": "floor", "name": "Floor pickup", "pickup": Vector3(0, 0, -4.5),
		"bay": Vector3(-6.2, 0, 5.2), "number": "14",
		"route": [Vector3(0, 0, -3.5), Vector3(0, 0, 5.2), Vector3(-6.2, 0, 5.2)],
	},
	{
		"id": "raised", "name": "Raised pickup", "pickup": Vector3(0, 0.90, -5.2),
		"bay": Vector3(6.2, 0, 1.7), "number": "21",
		"route": [Vector3(0, 0, -4.2), Vector3(0, 0, 1.7), Vector3(6.2, 0, 1.7)],
	},
]
const YARD_JOB := {
	"id": "yard", "name": "Workyard race", "pickup": Yard.PLAYER_PICKUP,
	"bay": Yard.PLAYER_BAY, "number": "31", "start": Yard.PLAYER_START,
	"route": [Yard.PLAYER_PICKUP + Vector3.BACK, Yard.PLAYER_BAY],
	"mass": Yard.LOAD_MASS, "yard": true,
}
const LESSONS: Array[Dictionary] = [
	{
		"id": "practice_reverse", "name": "Reverse parking", "lesson": true, "reverse_only": true,
		"pickup": Vector3.ZERO, "start": Vector3(0, 0.407, 3.6),
		"bay": Vector3(0, 0, 7.2), "number": "01",
		"route": [Vector3(0, 0, 4.6), Vector3(0, 0, 7.2)],
	},
	{
		"id": "practice_floor", "name": "Floor lift", "lesson": true, "mass": 550.0,
		"pickup": Vector3(0, 0, 0.2), "start": Vector3(0, 0.407, 3.5),
		"bay": Vector3(0, 0, 6.3), "number": "02",
		"route": [Vector3(0, 0, 1.2), Vector3(0, 0, 6.3)],
	},
	{
		"id": "practice_raised", "name": "Shelf lift", "lesson": true, "mass": 550.0,
		"pickup": Vector3(0, 0.90, 0.2), "start": Vector3(0, 0.407, 3.5),
		"bay": Vector3(0, 0, 6.3), "number": "03",
		"route": [Vector3(0, 0, 1.2), Vector3(0, 0, 6.3)],
	},
]

enum Phase { READY, RUNNING, FINISHED, RECOVERY }

@onready var warehouse = $World
@onready var truck: RigidBody3D = $Truck
@onready var mast = $Truck/MastMount
@onready var pallet: Pallet = $PracticePallet
@onready var controls = $DriveInput
@onready var hud = $JobHUD
@onready var camera_rig = $CameraRig

var job_index := 0
var jobs: Array[Dictionary] = [JOBS[0], JOBS[1], YARD_JOB]
var yard: Yard
var rival: Rival
var phase := Phase.READY
var elapsed := 0.0
var collected := false
var best_path := BEST_PATH
var options_path := OPTIONS_PATH
var _settled_for := 0.0
var _unstable_for := 0.0
var _pending_job := -1
var _pending_start := false
var _pending_profile := -1
var _markers: Node3D
var _best := ConfigFile.new()
var _options := ConfigFile.new()
var _recovery_message := ""
var _new_best := false
var _reported_rival_time := 0.0


func _ready() -> void:
	jobs.append_array(LESSONS)
	_best.load(best_path)
	_options.load(options_path)
	var profile := clampi(int(_options.get_value("play", "truck", 0)), 0, Truck.PROFILES.size() - 1)
	truck.apply_profile(profile)
	controls.sound_enabled = bool(_options.get_value("play", "sound", true))
	camera_rig.set_cab_view(bool(_options.get_value("play", "cab", false)))
	camera_rig.view_changed.connect(func(_cab: bool) -> void: _save_options())
	hud.job_selected.connect(select_job)
	hud.action_pressed.connect(start_or_restart)
	hud.truck_pressed.connect(cycle_truck)
	hud.show_sound(controls.sound_enabled)
	hud.sound_pressed.connect(_toggle_sound)
	hud.pause_pressed.connect(_toggle_pause)
	hud.android_back.connect(_android_back)
	_reset_job(0, false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and is_node_ready() and phase == Phase.RUNNING:
		_set_paused(true)


func _android_back() -> void:
	if phase == Phase.RUNNING:
		_toggle_pause()
	elif job_index != 0:
		select_job(0)
	else:
		get_tree().quit()


func _toggle_pause() -> void:
	if phase == Phase.RUNNING:
		_set_paused(not get_tree().paused)


func _set_paused(paused: bool) -> void:
	if paused == get_tree().paused:
		return
	controls.clear_held()
	get_tree().paused = paused
	_update_hud()


func _toggle_sound() -> void:
	controls.sound_enabled = not controls.sound_enabled
	hud.show_sound(controls.sound_enabled)
	_save_options()


func _save_options() -> void:
	_options.set_value("play", "truck", truck.profile_index)
	_options.set_value("play", "sound", controls.sound_enabled)
	_options.set_value("play", "cab", camera_rig.in_cab)
	if _options.save(options_path) != OK:
		push_warning("Could not save ForkLeft options.")


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_1:
			select_job(0)
		KEY_2:
			select_job(1)
		KEY_3:
			select_job(2)
		KEY_4:
			select_job(3)
		KEY_5:
			select_job(4)
		KEY_6:
			select_job(5)
		KEY_T:
			cycle_truck()
		KEY_ENTER, KEY_KP_ENTER:
			start_or_restart()
		_:
			return
	get_viewport().set_input_as_handled()


func select_job(index: int) -> void:
	if index >= 0 and index < jobs.size() and (index != job_index or _pending_job >= 0):
		_pending_job = index
		_pending_start = false


func start_or_restart() -> void:
	if _pending_job < 0:
		_pending_job = job_index
		_pending_start = true
		_set_paused(false)


func select_truck(index: int) -> void:
	if index >= 0 and index < Truck.PROFILES.size() and index != truck.profile_index:
		_pending_profile = index
		_pending_start = false


func cycle_truck() -> void:
	select_truck((truck.profile_index + 1) % Truck.PROFILES.size())


func _physics_process(delta: float) -> void:
	if _pending_job >= 0 or _pending_profile >= 0:
		var next_job := _pending_job if _pending_job >= 0 else job_index
		var start_now := _pending_start
		_pending_job = -1
		_pending_start = false
		if _pending_profile >= 0:
			truck.apply_profile(_pending_profile)
			_pending_profile = -1
			_save_options()
		_reset_job(next_job, start_now)
		return
	if phase != Phase.RUNNING:
		if phase == Phase.FINISHED and _is_yard() and rival.finish_time != _reported_rival_time:
			_update_hud()
		return
	elapsed += delta
	var job := jobs[job_index]
	var unstable := truck.global_basis.y.y < 0.45
	_unstable_for = _unstable_for + delta if unstable else 0.0
	if _unstable_for > 0.65 or truck.position.y < -1.0:
		_recover("Truck tipped")
		return
	if job.get("reverse_only", false):
		_check_finish(_parked_in(job.bay), delta)
		return
	var pickup: Vector3 = job.pickup
	if not collected and pallet.position.y > pickup.y + 0.10 and mast.fork_contacts(pallet):
		collected = true
	var centre_x := Yard.CENTRE if _is_yard() else 0.0
	if pallet.position.y < -0.5 or absf(pallet.position.x - centre_x) > 10.5 or absf(pallet.position.z) > 11.5:
		_recover("Load lost")
		return
	if pallet.global_basis.y.y < 0.5 and pallet.linear_velocity.length() < 0.10 and pallet.angular_velocity.length() < 0.18:
		_recover("Load overturned")
		return

	_check_finish(collected and _ready_to_deliver(job.bay), delta)


func _check_finish(settled: bool, delta: float) -> void:
	if settled:
		_settled_for += delta
		if _settled_for >= SETTLE_TIME:
			_finish()
			return
	else:
		_settled_for = 0.0
	_update_hud()


func _parked_in(bay: Vector3) -> bool:
	if truck.global_basis.z.z < 0.95 or truck.global_basis.y.y < 0.97:
		return false
	if truck.linear_velocity.length() > 0.15 or truck.angular_velocity.length() > 0.16:
		return false
	var half: Vector3 = Truck.PROFILES[truck.profile_index].size * 0.5
	for x: float in [-half.x, half.x]:
		for z: float in [-half.z + 0.02, half.z + 0.02]:
			var corner := truck.to_global(Vector3(x, 0, z)) - bay
			if absf(corner.x) > BAY_HALF.x or absf(corner.z) > BAY_HALF.y:
				return false
	return true


func _ready_to_deliver(bay: Vector3) -> bool:
	return Delivery.is_ready(pallet, mast, bay)


func _reset_job(index: int, start_now: bool) -> void:
	var changed := _markers == null or index != job_index
	job_index = index
	var job := jobs[index]
	_reset_layout(start_now)
	if changed:
		_build_markers(job)
	controls.driving_enabled = start_now
	var has_load: bool = not job.get("reverse_only", false)
	controls.fork_controls = has_load
	controls.clear_held()
	mast.reset()
	_reset_body(truck, job.get("start", START), not start_now)
	truck.rear_angle = 0.0
	var pickup: Vector3 = job.pickup
	pallet.mass = job.get("mass", Truck.PROFILES[truck.profile_index].warehouse_load)
	pallet.visible = has_load
	pallet.collision_layer = 4 if has_load else 0
	pallet.collision_mask = 15 if has_load else 0
	_reset_body(pallet, pickup + Vector3.UP * 0.002, not start_now or not has_load)
	pallet.tine_contact = false
	pallet.tine_truck = null
	phase = Phase.RUNNING if start_now else Phase.READY
	elapsed = 0.0
	collected = false
	_settled_for = 0.0
	_unstable_for = 0.0
	_recovery_message = ""
	_new_best = false
	_reported_rival_time = 0.0
	_update_hud()


func _reset_body(body: RigidBody3D, location: Vector3, hold: bool) -> void:
	Delivery.reset_body(body, location, hold)


func _reset_layout(start_now: bool) -> void:
	var in_yard := _is_yard()
	warehouse.visible = not in_yard
	if in_yard and yard == null:
		yard = Yard.new()
		yard.name = "Workyard"
		add_child(yard)
		rival = Rival.new()
		rival.name = "Rival"
		rival.crossing = yard.crossing
		yard.add_child(rival)
	if yard != null:
		yard.visible = in_yard
		yard.crossing.reset(in_yard and start_now)
		rival.reset(in_yard and start_now)


func _is_yard() -> bool:
	return jobs[job_index].get("yard", false)


func _finish() -> void:
	var job := jobs[job_index]
	if not job.get("lesson", false):
		var id: String = job.id
		var previous := float(_best.get_value("times", id, 0.0))
		_new_best = previous <= 0.0 or elapsed < previous
		if _new_best:
			_best.set_value("times", id, elapsed)
			if _best.save(best_path) != OK:
				push_warning("Could not save ForkLeft best time.")
	phase = Phase.FINISHED
	_stop_driving()


func _recover(message: String) -> void:
	_recovery_message = message
	phase = Phase.RECOVERY
	if _is_yard():
		yard.crossing.halt()
		rival.halt()
	_stop_driving()


func _stop_driving() -> void:
	controls.driving_enabled = false
	controls.clear_held()
	_update_hud()


func _update_hud() -> void:
	var job := jobs[job_index]
	var best := float(_best.get_value("times", job.id, 0.0))
	var rival_time := rival.finish_time if _is_yard() else 0.0
	_reported_rival_time = rival_time
	var objective: String
	var action := "Restart"
	match phase:
		Phase.READY:
			objective = job.name + "  ·  Bay " + job.number
			if not job.get("reverse_only", false):
				objective += "  ·  %d kg" % roundi(pallet.mass)
			action = "Start"
		Phase.RUNNING:
			if job.get("reverse_only", false):
				objective = "Reverse into bay " + job.number + " and stop"
			elif _is_yard() and yard.crossing.warning_at(truck.position):
				objective = "Cross traffic  ·  Wait"
			elif collected:
				objective = "Deliver to bay " + job.number
			elif (job.pickup as Vector3).y > 0.0:
				objective = "Pick up from the 0.90 m shelf"
			else:
				objective = "Pick up the floor pallet"
		Phase.FINISHED:
			objective = "New best" if _new_best else "Delivered"
			if job.get("lesson", false):
				objective = "Practice complete"
			if _is_yard():
				objective = "Rival wins" if rival_time > 0.0 and rival_time < elapsed else "You win"
				if _new_best:
					objective += "  ·  New best"
			action = "Try again" if job.get("lesson", false) else "Race again"
		Phase.RECOVERY:
			objective = _recovery_message
	var status := JobHUD.Status.IDLE
	if phase == Phase.RUNNING:
		status = JobHUD.Status.PAUSE if get_tree().paused else JobHUD.Status.ACTIVE
	hud.show_job(job_index, elapsed, best, objective, action, Truck.PROFILES[truck.profile_index], rival_time, status)


func _build_markers(job: Dictionary) -> void:
	if _markers != null:
		_markers.get_parent().remove_child(_markers)
		_markers.queue_free()
	_markers = Node3D.new()
	_markers.name = "JobMarkers"
	var layout: Node3D = yard if _is_yard() else warehouse
	layout.add_child(_markers)
	var pickup: Vector3 = job.pickup
	var bay: Vector3 = job.bay
	var route: Array = job.route
	var pickup_floor := Vector3(pickup.x, 0.0, pickup.z)
	var paint := Kit.Builder.new()
	var has_load: bool = not job.get("reverse_only", false)
	if has_load:
		var toward := ((route[0] as Vector3) - pickup_floor) * Vector3(1, 0, 1)
		_pickup_circle(paint, pickup_floor, toward.normalized() if toward.length() > 0.01 else Vector3.BACK,
			job.number)
	var last: Vector3 = route[route.size() - 1]
	var approach := (last - (route[route.size() - 2] as Vector3)).normalized()
	_bay_outline(paint, bay, BAY_HALF, approach, job.number)
	_route(paint, route, bay, approach)
	# Dispatch line: an ivory bar with yellow ends.
	var start: Vector3 = job.get("start", START)
	var line_centre := start * Vector3(1, 0, 1) + Vector3(0, 0.02, -1.20)
	paint.box(line_centre, Vector3(2.6, 0.013, 0.10), Kit.IVORY)
	for side: float in [-1.0, 1.0]:
		paint.box(line_centre + Vector3(side * 1.25, 0.002, 0), Vector3(0.14, 0.013, 0.14), Kit.ENAMEL)
	paint.build(_markers, "Paint", false, true)
	if has_load:
		_sign("PICKUP", pickup_floor + Vector3(-0.90, pickup.y + 0.78, -0.50), Kit.INK)
	_sign("BAY " + job.number, bay + Vector3(0, 1.3, -1.30), Kit.INK)
	if pickup.y > 0.0:
		var shelf_centre := pickup - Vector3(0, pickup.y * 0.5, 0.02)
		var shelf_size := Vector3(1.16, pickup.y, 0.94)
		warehouse.solid(_markers, "PickupShelf", shelf_centre, shelf_size)
		Pieces.pickup_stand(_markers, shelf_centre, shelf_size)


## Dashed assembly-arrow route with rounded corners, ending at the bay's entry edge.
func _route(paint, route: Array, bay: Vector3, approach: Vector3) -> void:
	var points := PackedVector3Array()
	for point: Vector3 in route:
		points.append(point)
	var entry_gap := absf(approach.dot(Vector3(BAY_HALF.x, 0, BAY_HALF.y))) + 0.25
	points[points.size() - 1] = bay - approach * entry_gap
	var path := PackedVector3Array([points[0]])
	for i: int in range(1, points.size() - 1):
		var into := (points[i] - points[i - 1]).normalized()
		var out := (points[i + 1] - points[i]).normalized()
		var radius := minf(1.4, minf(points[i].distance_to(points[i - 1]), points[i].distance_to(points[i + 1])) * 0.45)
		var start := points[i] - into * radius
		var finish := points[i] + out * radius
		for step: int in 9:
			var t := step / 8.0
			path.append(start.lerp(points[i], t).lerp(points[i].lerp(finish, t), t))
	path.append(points[points.size() - 1])
	# Wide solid ivory band, with dashed edge lines either side.
	var lift := Vector3.UP * 0.017
	var travelled := 0.0
	var next_dash := 0.25
	for i: int in range(path.size() - 1):
		var from := path[i]
		var to := path[i + 1]
		var length := from.distance_to(to)
		if length < 0.001:
			continue
		var direction := (to - from).normalized()
		var side := direction.cross(Vector3.UP)
		# Overlap the band pieces a little so curve joints stay closed.
		paint.stripe(from - direction * 0.03 + lift, to + direction * 0.03 + lift, 0.15, Kit.IVORY)
		while next_dash <= travelled + length:
			var at := from + direction * (next_dash - travelled) + lift
			for offset: float in [-0.25, 0.25]:
				var edge := at + side * offset
				paint.stripe(edge - direction * 0.13, edge + direction * 0.13, 0.05, Kit.IVORY)
			next_dash += 0.46
		travelled += length
	var tip := path[path.size() - 1] + lift
	paint.arrow(tip + approach * 0.1, approach, 0.42, 0.6, Kit.IVORY)


## Delivery bay: dashed ivory outline with solid L corners, a big stencilled bay number
## and a filled chevron pointing in from the approach side.
func _bay_outline(paint, centre: Vector3, half: Vector2, approach: Vector3, number: String) -> void:
	var y := Vector3.UP * 0.024
	var arm := 0.5
	var corners: Array[Vector3] = []
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var corner := centre + Vector3(x * half.x, 0, z * half.y) + y
			corners.append(corner)
			paint.box(corner - Vector3(x * (arm * 0.5 - 0.06), 0, 0), Vector3(arm, 0.012, 0.12), Kit.IVORY)
			paint.box(corner - Vector3(0, 0, z * (arm * 0.5 - 0.06)), Vector3(0.12, 0.012, arm), Kit.IVORY)
	# Dashed sides between the corner marks.
	for pair: Array in [[0, 1], [2, 3], [0, 2], [1, 3]]:
		var from: Vector3 = corners[pair[0]]
		var to: Vector3 = corners[pair[1]]
		var direction := (to - from).normalized()
		var span := from.distance_to(to) - arm * 2.0
		var dashes := maxi(1, roundi(span / 0.42))
		var pitch := span / dashes
		for d: int in dashes:
			var at := from + direction * (arm + pitch * (d + 0.5))
			paint.stripe(at - direction * pitch * 0.3, at + direction * pitch * 0.3, 0.06, Kit.IVORY, 0.012)
	paint.arrow(centre - approach * 0.25 + y, approach, 0.42, 0.62, Kit.IVORY)
	var tag := Kit.label(number, 0.85, Kit.IVORY, true, true)
	tag.basis = Basis(Vector3.UP, atan2(-approach.x, -approach.z)) * Basis(Vector3.RIGHT, -PI * 0.5)
	tag.position = centre + approach * 0.45 + y + Vector3.UP * 0.004
	_markers.add_child(tag)


## Pickup spot: an ivory circle round the load, with the job number beside it.
func _pickup_circle(paint, centre: Vector3, toward: Vector3, number: String) -> void:
	paint.ring(centre + Vector3.UP * 0.022, 0.95, 0.07, Kit.IVORY)
	var tag := Kit.label(number, 0.4, Kit.IVORY, true, true)
	var heading := -toward
	tag.basis = Basis(Vector3.UP, atan2(-heading.x, -heading.z)) * Basis(Vector3.RIGHT, -PI * 0.5)
	tag.position = centre + toward.cross(Vector3.UP) * 1.25 + Vector3.UP * 0.026
	_markers.add_child(tag)


func _sign(caption: String, location: Vector3, colour: Color) -> void:
	var sign := Label3D.new()
	sign.text = caption
	sign.font_size = 50
	sign.pixel_size = 0.005
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.modulate = colour
	sign.outline_modulate = Kit.IVORY
	sign.outline_size = 14
	sign.position = location
	_markers.add_child(sign)
