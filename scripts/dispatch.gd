extends Node3D

signal main_menu_requested
signal story_started
signal practice_requested(lesson: int)

var order := {}
var company_owner: Career
var worksite: Node
var _ending := false
var _first_lift := false
var _opening_delivery := false
var _delivery_helpers := false
var _bay_edges: Node3D
const BAY_PAINT := Color("ffcf39")
var _saved_count := 0
var _resume_order := true
var _intro_steps := OrientationSteps.new()

const ReceivingShell := preload("res://art/kit/receiving_shell.gd")
const Pallet := preload("res://scripts/pallet.gd")
const Kit := preload("res://art/kit/service_kit.gd")
const Pieces := preload("res://art/kit/pieces.gd")
const Props := preload("res://scripts/scenery_props.gd")
const Delivery := preload("res://scripts/delivery.gd")
const TimberYard := preload("res://scripts/timber_yard.gd")
const Yard := preload("res://scripts/workyard.gd")
const MachineShop := preload("res://scripts/machine_shop.gd")
const Rival := preload("res://scripts/rival.gd")
const Holt := preload("res://scripts/holt.gd")
const JobBoard := preload("res://scripts/job_board.gd")
const Truck := preload("res://scripts/truck.gd")
const JobHUD := preload("res://scripts/job_hud.gd")
const WorkRadio := preload("res://scripts/work_radio.gd")
const AudioMix := preload("res://scripts/audio_mix.gd")
const Venues := preload("res://scripts/venue_catalogue.gd")
const WorkVenue := preload("res://scripts/work_venue.gd")
const OutdoorSky := preload("res://art/kit/outdoor_sky.gd")
const NightLighting := preload("res://art/kit/night_lighting.gd")
const TruckLights := preload("res://art/kit/truck_lights.gd")
const Rain := preload("res://art/kit/rain.gd")
const RoadPlates := preload("res://art/kit/road_plates.gd")
const FleetTrim := preload("res://scripts/fleet_trim.gd")
const ForkCamera := preload("res://art/kit/fork_camera.gd")
const ForkLaser := preload("res://art/kit/fork_laser.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Career := preload("res://scripts/career.gd")
const Economy := preload("res://scripts/career_economy.gd")
const PaidShift := preload("res://scripts/paid_shift.gd")
const RackFrame := preload("res://scripts/rack_frame.gd")
const MedalArt := preload("res://scripts/medal_art.gd")
const TrialGhost := preload("res://scripts/trial_ghost.gd")
const OrientationSteps := preload("res://scripts/orientation.gd")
const Hints := preload("res://scripts/shift_hints.gd")
const AisleBlock := preload("res://scripts/aisle_block.gd")
const Sound := preload("res://scripts/work_audio_clips.gd").Sound
const DOCK_STAMP_STAND_UP := 2.2
const DOCK_STAMP_SEATED := 6.0
const Operator := preload("res://art/kit/operator_art.gd")
const BEST_PATH := "user://best_times.cfg"
const OPTIONS_PATH := "user://options.cfg"
const PALLET_SCENE := preload("res://scenes/pallet.tscn")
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
const SWITCHBACK_JOB := {
	"id": "switchback", "name": "Rack switchback", "pickup": Vector3(0, 0.90, -5.2),
	"bay": Vector3(6.7, 0, 7.1), "number": "24", "start": Vector3(0, 0.407, 3.5),
	"route": [Vector3(0, 0, -4.2), Vector3(0, 0, 1.45), Vector3(6.7, 0, 1.45), Vector3(6.7, 0, 7.1)],
	"switchback": true,
}
const FIT_OFFSET := 0.18
const FIT_HALF_SPACING := 0.20
const FORK_FIT_JOB := {
	"id": "practice_fork_fit", "name": "Fork fit", "lesson": true, "mass": 550.0, "truck": 1,
	"pickup": Vector3(FIT_OFFSET, 0, 0.2), "start": Vector3(0, 0.407, 3.5),
	"bay": Vector3(0, 0, 6.3), "number": "04",
	"route": [Vector3(0, 0, 1.2), Vector3(0, 0, 6.3)],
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
const RECEIVING_JOB := {"id": "morning_receiving", "truck": Truck.STARTER}
const PINE_X := 116.0
const NORTHLINE_X := 184.0
const PORT_X := 445.0
## Time trials at career sites. Positions are world positions. "site" is the layout the course
## borrows, "cargo" the load for each truck that runs it (any truck not listed takes "default").
const PINE_JOB := {
	"id": "pine_crossing", "name": "Pine Market crossing", "number": "B1",
	"goal": "Take the produce across the crossing to Cooler B",
	"pickup": Vector3(PINE_X + 3.6, 0, 9.4), "bay": Vector3(PINE_X + 1.2, 0, -12.2),
	"start": Vector3(PINE_X + 3.6, 0.407, 12.75),
	"route": [Vector3(PINE_X + 3.6, 0, 8.4), Vector3(PINE_X + 3.6, 0, 4.0), Vector3(PINE_X + 1.2, 0, -4.0),
		Vector3(PINE_X + 1.2, 0, -12.2)],
	"bay_half": Vector2(1.04, 0.88), "forward": true, "crossing_penalty": 5.0,
	"site": {"id": "trial_pine_crossing", "venue": "pine", "pickups": [Vector3(PINE_X + 3.6, 0, 9.4)],
		"drops": [Vector3(PINE_X + 1.2, 0, -12.2)]},
	"cargo": {"default": {"cargo_kind": "produce", "cargo_colour": Color("788058"), "mass": 420.0}},
}
const NORTHLINE_JOB := {
	"id": "northline_high_bay", "name": "Northline high bay", "number": "F2",
	"goal": "Pull the top pallet from F2 and set it down by the freezer door",
	"pickup": Vector3(NORTHLINE_X - 2.3, 4.10, -11.45), "bay": Vector3(NORTHLINE_X - 2.3, 0, -5.6),
	"start": Vector3(NORTHLINE_X - 2.3, 0.437, -0.4),
	"route": [Vector3(NORTHLINE_X - 2.3, 0, -9.6), Vector3(NORTHLINE_X - 2.3, 0, -5.6)],
	"shelf": false,
	"site": {"id": "trial_northline_high_bay", "venue": "northline",
		"pickups": [Vector3(NORTHLINE_X - 2.3, 4.10, -11.45)], "drops": [Vector3(NORTHLINE_X - 2.3, 0, -5.6)]},
	"cargo": {"default": {"cargo_kind": "wrapped", "cargo_colour": Color("789ca9"), "mass": 600.0}},
}
const WILLOW_JOB := {
	"id": "willow_mud_lane", "name": "Willow mud lane", "number": "E1",
	"goal": "Bring the load down the mud lane to pad E1",
	"pickup": Vector3(Contracts.TIMBER_X + 4.2, 0, -7.45), "bay": Vector3(Contracts.TIMBER_X + 4.2, 0, 4.0),
	"start": Vector3(Contracts.TIMBER_X + 4.2, 0.5, -2.4),
	"route": [Vector3(Contracts.TIMBER_X + 4.2, 0, -6.4), Vector3(Contracts.TIMBER_X + 4.2, 0, 4.0)],
	"site": {"id": "trial_willow_mud_lane", "timber_yard": true},
	"cargo": {
		"default": {"timber": true, "mass": 1150.0},
		Truck.ROUGH_HEAVY: {"steel": true, "mass": 2200.0, "cargo_colour": Color("777b6e")},
		Truck.INDUSTRIAL: {"cargo_kind": "machine_skid", "mass": 2600.0, "cargo_colour": Color("ac6b56")},
	},
}
const PORT_JOB := {
	"id": "port_mason_stack", "name": "Port Mason container stack", "number": "S1",
	"goal": "Lock on the empty, lift it clear and stack it on S1",
	"pickup": Vector3(PORT_X - 1.0, 0, 10.0), "bay": Vector3(PORT_X - 1.0, Pallet.CONTAINER_SIZE.y, -15.0),
	"start": Vector3(PORT_X - 1.0, 0.8, 17.6),
	"route": [Vector3(PORT_X - 1.0, 0, 6.0), Vector3(PORT_X - 1.0, 0, -15.0)],
	"bay_half": Vector2(3.40, 1.59), "shelf": false,
	"site": {"id": "trial_port_mason_stack", "venue": "port_mason", "stack": true,
		"pickups": [Vector3(PORT_X - 1.0, 0, 10.0)], "drops": [Vector3(PORT_X - 1.0, Pallet.CONTAINER_SIZE.y, -15.0)]},
	"cargo": {"default": {"cargo_kind": "container", "cargo_colour": Color("92704a"), "mass": 2250.0}},
}
## Practice lessons for career mechanics. "teach" picks the step prompts, "truck" the truck they use.
## The reach and locks lessons borrow the Northline and Port Mason course layouts.
const DRIVE_LOCK_LESSON := {
	"id": "practice_drive_lock", "name": "Drive lock and Park", "lesson": true, "teach": "drive_lock",
	"no_load": true, "goal": "Lock your speed, brake, then park in Bay 05",
	"pickup": Vector3.ZERO, "start": Vector3(0, 0.407, 6.4), "bay": Vector3(0, 0, -5.4), "number": "05",
	"route": [Vector3(0, 0, 4.4), Vector3(0, 0, -5.4)],
}
const REACH_LESSON := {
	"id": "practice_reach", "name": "Reach slide at height", "lesson": true, "teach": "reach",
	"truck": Truck.REACH, "number": "F2",
	"goal": "Slide the mast out under the top pallet in F2 and bring it down to the bay",
	"pickup": Vector3(NORTHLINE_X - 2.3, 4.10, -11.45), "bay": Vector3(NORTHLINE_X - 2.3, 0, -5.6),
	"start": Vector3(NORTHLINE_X - 2.3, 0.437, -0.4),
	"route": [Vector3(NORTHLINE_X - 2.3, 0, -9.6), Vector3(NORTHLINE_X - 2.3, 0, -5.6)],
	"shelf": false,
	"site": {"id": "trial_northline_high_bay", "venue": "northline",
		"pickups": [Vector3(NORTHLINE_X - 2.3, 4.10, -11.45)], "drops": [Vector3(NORTHLINE_X - 2.3, 0, -5.6)]},
	"cargo": {"default": {"cargo_kind": "wrapped", "cargo_colour": Color("789ca9"), "mass": 600.0}},
}
const STAMP_LESSON := {
	"id": "practice_stamp", "name": "Stand-up trailer stamp", "lesson": true, "teach": "stamp",
	"truck": Truck.STAND_UP, "mass": 510.0, "number": "T1", "heading": PI,
	"goal": "Load T1 in the trailer, then back into Check-in and stamp the manifest",
	"pickup": Vector3(-4, 0, 7.9), "start": Vector3(-4, 0.407, 5.15), "bay": Vector3(-4, 0, 17.55),
	"bay_half": Contracts.TRAILER_BAY_HALF,
	"route": [Vector3(-4, 0, 8.9), Vector3(-4, 0, 17.55)],
}
const LOCKS_LESSON := {
	"id": "practice_locks", "name": "Container locks", "lesson": true, "teach": "locks",
	"truck": Truck.HANDLER, "number": "S1",
	"goal": "Lock on to the empty, stack it on S1 and open the locks",
	"pickup": Vector3(PORT_X - 1.0, 0, 10.0), "bay": Vector3(PORT_X - 1.0, Pallet.CONTAINER_SIZE.y, -15.0),
	"start": Vector3(PORT_X - 1.0, 0.8, 17.6),
	"route": [Vector3(PORT_X - 1.0, 0, 6.0), Vector3(PORT_X - 1.0, 0, -15.0)],
	"bay_half": Vector2(3.40, 1.59), "shelf": false,
	"site": {"id": "trial_port_mason_stack", "venue": "port_mason", "stack": true,
		"pickups": [Vector3(PORT_X - 1.0, 0, 10.0)], "drops": [Vector3(PORT_X - 1.0, Pallet.CONTAINER_SIZE.y, -15.0)]},
	"cargo": {"default": {"cargo_kind": "container", "cargo_colour": Color("92704a"), "mass": 2250.0}},
}
## Gold, silver and bronze times in seconds per course and truck. The trucks listed are the ones
## that fit the course. Gold is about 1.2x a scripted run in timed_jobs.gd, silver 1.6x and
## bronze 2.2x. Trucks without a scripted run on a course are scaled from one that has one.
const MEDAL_TIMES := {
	"floor": {
		Truck.COUNTERBALANCE: [27.5, 36.5, 50.0], Truck.COMPACT: [27.5, 36.5, 50.0],
		Truck.STARTER: [29.0, 38.5, 53.0], Truck.STAND_UP: [28.5, 38.0, 52.0],
	},
	"raised": {
		Truck.COUNTERBALANCE: [30.5, 41.0, 56.0], Truck.COMPACT: [30.5, 41.0, 56.0],
		Truck.STARTER: [32.0, 43.0, 59.0], Truck.STAND_UP: [31.5, 42.0, 58.0],
	},
	"yard": {
		Truck.COUNTERBALANCE: [20.0, 26.5, 36.5], Truck.COMPACT: [19.5, 26.0, 35.5],
		Truck.STARTER: [21.0, 28.0, 38.5], Truck.PNEUMATIC: [20.0, 26.5, 36.5],
		Truck.ROUGH_NIMBLE: [20.5, 27.5, 37.5],
	},
	"switchback": {
		Truck.COUNTERBALANCE: [43.0, 57.0, 78.5], Truck.COMPACT: [43.0, 57.5, 79.0],
		Truck.STARTER: [45.0, 60.0, 82.5], Truck.STAND_UP: [44.5, 59.5, 81.5],
	},
	"pine_crossing": {
		Truck.STARTER: [23.0, 30.5, 42.0], Truck.COMPACT: [18.0, 23.5, 32.5], Truck.STAND_UP: [22.5, 30.0, 41.0],
	},
	"northline_high_bay": {Truck.REACH: [35.0, 47.0, 64.5]},
	"willow_mud_lane": {
		Truck.ROUGH_NIMBLE: [19.0, 25.5, 35.0], Truck.ROUGH_HEAVY: [24.5, 32.5, 44.5],
		Truck.INDUSTRIAL: [21.5, 28.5, 39.0],
	},
	"port_mason_stack": {Truck.HANDLER: [22.5, 30.0, 41.0]},
}
## Bump when MEDAL_TIMES changes, so saved medals are worked out again from the saved best times.
const MEDAL_TABLE := 3

enum Phase { READY, RUNNING, FINISHED, RECOVERY }

@onready var warehouse = $World
@onready var truck: RigidBody3D = $Truck
@onready var mast = $Truck/MastMount
@onready var pallet: Pallet = $PracticePallet
@onready var _practice_pallet: Pallet = $PracticePallet
@onready var controls = $DriveInput
@onready var feedback = $DriveInput/TruckFeedback
@onready var hud = $JobHUD
@onready var camera_rig = $CameraRig

var job_index := 0
var jobs: Array[Dictionary] = [JOBS[0], JOBS[1], YARD_JOB]
var yard: Yard
var timber_yard: TimberYard
var shop: MachineShop
var rival: Rival
## Holt Lifting's truck on a two-crew shift, or null.
var holt: Rival
var shift: PaidShift
var work_venue: WorkVenue
var _crossing_wait := false
var phase := Phase.READY
var elapsed := 0.0
var collected := false
var best_path := BEST_PATH
var options_path := OPTIONS_PATH
var entry_job := JobHUD.PAID_SHIFT
var from_main_menu := false
var career_path := ""
var career: Career
var _contract := Contracts.RECEIVING
var _contract_id := "morning_receiving"
var _shift_day := 0
var _settlement_saved := false
var _save_notice := ""
var shared_radio: WorkRadio
var _settled_for := 0.0
var _unstable_for := 0.0
var _pending_job := -1
var _pending_start := false
var _pending_profile := -1
var _selected_profile := 0
var _markers: Node3D
var _contract_props: Node3D
var _best := ConfigFile.new()
var _options := ConfigFile.new()
var _radio: WorkRadio
var _recovery_message := ""
var _new_best := false
var _reported_rival_time := 0.0
var _dock_stamp := -1
var _dock_stamp_left := 0.0
var _operator: Operator
var _operator_onboard := Transform3D.IDENTITY
var _operator_profile := {}
var ghost: TrialGhost
var ghost_enabled := true
var _recording := PackedFloat32Array()
var _next_sample := 0.0
var _run_medal := MedalArt.NONE
## Load for a site course, used as `pallet` in place of the practice pallet, and the cargo it was made from.
var _trial_load: Pallet
var _trial_cargo := {}
## Seconds added this run for driving onto a crossing in use, and whether the current pass already counted.
## Kept out of `elapsed` so the ghost timeline stays smooth; run_time() adds it.
var penalty := 0.0
var _crossing_fault := false
## Step tracker while Orientation runs, otherwise null.
var _orientation: OrientationSteps
var hints_enabled := true
var _shift_mechanics: Array[String] = []
var _drive_held := 0.0
var _hints_shown := {}
## Upgrades, paint and condition of the truck in use, as Career.truck_kit() gives them.
var _kit := {"upgrades": [], "paint": 0, "condition": 100}
## Drive lock lesson: 0 waits for the lock, 1 for the brake to let it go, 2 for parking.
var _lesson_step := 0
## Stamp lesson: seconds the load has sat ready at T1, and whether its manifest is stamped.
var _lesson_settled := 0.0
var _lesson_stamped := false


func _ready() -> void:
	jobs.append_array(LESSONS)
	jobs.append(SWITCHBACK_JOB)
	jobs.append(FORK_FIT_JOB)
	jobs.append(RECEIVING_JOB)
	jobs.append_array([PINE_JOB, NORTHLINE_JOB, WILLOW_JOB, PORT_JOB])
	jobs.append_array([DRIVE_LOCK_LESSON, REACH_LESSON, STAMP_LESSON, LOCKS_LESSON])
	if controls.handling.get("assisted", false):
		best_path = best_path.get_basename() + "-assisted.cfg"
	_best.load(best_path)
	_seed_medals()
	_options.load(options_path)
	var campaign: bool = order.has("mission") and not order.get("sandbox", false) and not order.has("challenge") and not order.get("demo", false)
	_opening_delivery = campaign and order.mission == 1 and not order.get("extra", false)
	_delivery_helpers = _opening_delivery or (campaign and bool(_options.get_value("play", "delivery_helpers", false)))
	ghost_enabled = bool(_options.get_value("play", "ghost", true))
	hints_enabled = bool(_options.get_value("play", "hints", true))
	ghost = TrialGhost.new()
	add_child(ghost)
	AudioMix.apply(_options)
	_selected_profile = clampi(int(_options.get_value("play", "truck", 0)), 0, Truck.PROFILES.size() - 1)
	controls.sound_enabled = bool(_options.get_value("play", "sound", true))
	_operator = Operator.new()
	_operator.name = "Operator"
	truck.get_node("TruckArt").add_child(_operator)
	controls.look_straight.connect(func() -> void: _operator.look_back(controls.looking_back))
	truck.hazard_struck.connect(_warn_shift)
	camera_rig.set_cab_view(bool(_options.get_value("play", "cab", false)))
	camera_rig.view_changed.connect(func(_cab: bool) -> void:
		_save_options()
		_fit_fork_camera())
	hud.job_selected.connect(select_job)
	hud.action_pressed.connect(start_or_restart)
	hud.truck_pressed.connect(cycle_truck)
	hud.trial_truck_selected.connect(select_truck)
	hud.show_sound(controls.sound_enabled)
	hud.sound_pressed.connect(_toggle_sound)
	_radio = shared_radio
	if _radio == null:
		_radio = WorkRadio.new()
		_radio.name = "WorkRadio"
		add_child(_radio)
	_radio.enabled = bool(_options.get_value("play", "music", true))
	hud.show_music(_radio.has_tracks(), _radio.enabled)
	hud.music_pressed.connect(_toggle_music)
	hud.show_ghost(ghost_enabled)
	hud.ghost_pressed.connect(_toggle_ghost)
	hud.pause_pressed.connect(_toggle_pause)
	hud.camera_pressed.connect(_change_camera_from_pause)
	hud.dispatch_pressed.connect(_return_to_dispatch)
	hud.clock_out_pressed.connect(_clock_out_shift)
	hud.dock_stamp_pressed.connect(_start_dock_stamp)
	hud.rush_answered.connect(_answer_rush)
	hud.android_back.connect(_android_back)
	hud.safe_area_changed.connect(controls.update_layout)
	controls.resized.connect(_fit_fork_camera)
	hud.safe_area_changed.connect(_fit_fork_camera)
	if from_main_menu:
		hud.use_main_menu()
		hud.main_menu_pressed.connect(func() -> void: main_menu_requested.emit())
	var receipt: Dictionary = {}
	if not career_path.is_empty() and entry_job == JobHUD.PAID_SHIFT:
		career = Career.new(career_path)
		hud.contract_selected.connect(select_contract)
		hud.dealer_purchase.connect(_buy_career_truck)
		hud.dealer_truck_selected.connect(_select_career_truck)
		hud.dealer_upgrade.connect(_buy_career_upgrade)
		hud.dealer_paint.connect(_paint_career_truck)
		hud.dealer_service.connect(_service_career_truck)
		hud.orientation_start_pressed.connect(_start_orientation)
		hud.orientation_skip_pressed.connect(_skip_orientation)
		hud.hints_pressed.connect(_toggle_hints)
		hud.show_hints(true, hints_enabled)
		if career.error == OK:
			receipt = career.pending_invoice()
			_pick_contract(receipt.get("contract", _dispatch_contract()))
		else:
			_save_notice = "Career save could not be opened."
	var profile := Operator.read_profile(_options)
	if career != null and career.error == OK:
		profile = Operator.normalise_profile(career.operator_profile(profile))
	_operator.dress(profile)
	_operator_profile = profile
	if not order.is_empty():
		_contract = order
		_contract_id = order.id
		if not order.get("handling", {}).is_empty():
			controls.handling = order.handling
		if company_owner != null:
			hud.leave_booked.connect(_exit_story)
			hud.tow_requested.connect(_tow)
			hud.practise_requested.connect(_practise_order)
			_operator_profile = Operator.normalise_profile(company_owner.operator_profile(profile))
			_operator.dress(_operator_profile)
	_reset_job(entry_job, not order.is_empty())
	if not receipt.is_empty():
		shift.invoice = receipt
		shift.delivered = receipt.delivered
		_settlement_saved = true
		phase = Phase.FINISHED
		_update_hud()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and is_node_ready() and phase == Phase.RUNNING:
		_set_paused(true)
	elif what == NOTIFICATION_EXIT_TREE and is_node_ready():
		# The environment resource can outlive this scene, so put back the dry day look on the way out.
		var environment: Environment = $WorldEnvironment.environment
		OutdoorSky.clear(environment)
		Rain.clear(environment, $Sun, camera_rig.camera)
		NightLighting.apply(environment, $Sun, null, "", [], false)


func _android_back() -> void:
	if phase == Phase.RUNNING:
		_toggle_pause()
	elif phase != Phase.READY:
		_return_to_dispatch()
	elif hud.close_dispatch_page():
		return
	elif from_main_menu:
		main_menu_requested.emit()
	elif job_index != JobHUD.PAID_SHIFT:
		select_job(JobHUD.PAID_SHIFT)
	else:
		get_tree().quit()


func _toggle_pause() -> void:
	if phase == Phase.RUNNING:
		_set_paused(not get_tree().paused)
	elif phase != Phase.READY:
		_return_to_dispatch()


func _change_camera_from_pause() -> void:
	if phase == Phase.RUNNING and get_tree().paused:
		camera_rig.set_cab_view(not camera_rig.in_cab)
		_set_paused(false)


func _return_to_dispatch() -> void:
	if not order.is_empty():
		if phase == Phase.FINISHED:
			_exit_story()
		return
	if shift != null and phase == Phase.RUNNING:
		return
	if _orientation != null and phase == Phase.FINISHED:
		if not _settlement_saved:
			_settlement_saved = career.finish_orientation(int(shift.invoice.net)) == OK
			_save_notice = "" if _settlement_saved else "Could not save this invoice. Try again."
			if not _settlement_saved:
				_update_hud()
				return
		_end_orientation()
		_pending_job = job_index
		_pending_start = false
		_set_paused(false)
		return
	if career != null and phase == Phase.FINISHED:
		if not _save_settlement():
			_update_hud()
			return
		if career.acknowledge_invoice() != OK:
			_save_notice = "Could not continue. Try again."
			_update_hud()
			return
		_save_notice = ""
		_pick_contract(_dispatch_contract())
	_pending_job = job_index
	_pending_start = false
	_set_paused(false)


func _start_orientation() -> void:
	if career == null or career.error != OK or phase != Phase.READY or _pending_start \
			or not career.orientation_pending():
		return
	_orientation = OrientationSteps.new()
	_contract = Contracts.ORIENTATION
	_contract_id = Contracts.ORIENTATION.id
	_save_notice = ""
	_pending_job = JobHUD.PAID_SHIFT
	_pending_start = true
	_set_paused(false)


func _skip_orientation() -> void:
	if career == null or phase != Phase.READY or _pending_start or not career.orientation_pending():
		return
	_save_notice = "" if career.finish_orientation(0) == OK else "Could not save. Try again."
	if _save_notice.is_empty():
		hud.open_job_board()
	_update_hud()


func _restart_orientation() -> void:
	_pending_job = JobHUD.PAID_SHIFT
	_pending_start = true
	_set_paused(false)


func _end_orientation() -> void:
	_orientation = null
	controls.highlight = ""
	_save_notice = ""
	_pick_contract(_dispatch_contract())
	hud.open_job_board()


func _finish_orientation() -> void:
	controls.highlight = ""
	shift.settle("Orientation complete", elapsed, mast)
	_settlement_saved = career.finish_orientation(int(shift.invoice.net)) == OK
	_save_notice = "" if _settlement_saved else "Could not save this invoice. Try again."
	phase = Phase.FINISHED
	_set_paused(false)
	_stop_driving()


func _dispatch_contract() -> String:
	if not career.accepted().is_empty():
		return career.accepted()
	for id: String in career.offers():
		if Contracts.equipment_requirement(career.contract_for(id), career.truck()).is_empty():
			return id
	return career.offers().front() if not career.offers().is_empty() else ""


func _pick_contract(id: String) -> void:
	_contract_id = id
	_contract = career.contract_for(id) if not id.is_empty() else Contracts.RECEIVING


func select_contract(id: String) -> void:
	if career == null or career.error != OK or phase != Phase.READY or _pending_start:
		return
	if id not in career.offers() or id == _contract_id:
		return
	_pick_contract(id)
	_pending_job = JobHUD.PAID_SHIFT


func _buy_career_truck(profile: int, trade: bool) -> void:
	if not _can_use_dealer():
		return
	var result := ERR_UNAVAILABLE
	match profile:
		Truck.COMPACT:
			result = career.buy_compact(trade)
		Truck.COUNTERBALANCE:
			result = career.buy_counterbalance()
		Truck.REACH:
			result = career.buy_reach()
		Truck.PNEUMATIC:
			result = career.buy_pneumatic()
		Truck.STAND_UP:
			result = career.buy_stand_up()
		Truck.ROUGH_NIMBLE, Truck.ROUGH_HEAVY:
			result = career.buy_rough_terrain(profile)
		Truck.INDUSTRIAL, Truck.HANDLER:
			result = career.buy_industrial(profile)
	_save_notice = "" if result == OK else "Purchase unavailable. Check your cash and truck."
	if result == OK:
		_pending_job = JobHUD.PAID_SHIFT
	else:
		_update_hud()


func _select_career_truck(index: int) -> void:
	if not _can_use_dealer():
		return
	var result := career.select_truck(index)
	_save_notice = "" if result == OK else "Could not select that truck. Try again."
	if result == OK:
		_pending_job = JobHUD.PAID_SHIFT
	else:
		_update_hud()


func _buy_career_upgrade(id: String) -> void:
	if not _can_use_dealer():
		return
	_dealer_result(career.buy_upgrade(career.truck(), id), "Upgrade unavailable. Check your cash.")


func _paint_career_truck(index: int) -> void:
	if not _can_use_dealer():
		return
	_dealer_result(career.repaint(career.truck(), index), "Paint unavailable. Check your cash.")


func _service_career_truck() -> void:
	if not _can_use_dealer():
		return
	_dealer_result(career.service(career.truck()), "Service unavailable. Check your cash.")


func _dealer_result(result: Error, failed: String) -> void:
	_save_notice = "" if result == OK else failed
	if result == OK:
		_pending_job = JobHUD.PAID_SHIFT
	else:
		_update_hud()


func _can_use_dealer() -> bool:
	return phase == Phase.READY and not _pending_start and career != null and career.error == OK and career.can_change_truck()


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


func _toggle_music() -> void:
	_radio.enabled = not _radio.enabled
	hud.show_music(_radio.has_tracks(), _radio.enabled)
	_save_options()


func _toggle_ghost() -> void:
	ghost_enabled = not ghost_enabled
	hud.show_ghost(ghost_enabled)
	_update_ghost()
	_save_options()


func _toggle_hints() -> void:
	hints_enabled = not hints_enabled
	hud.show_hints(career != null, hints_enabled)
	_save_options()
	_update_hud()


func _save_options() -> void:
	_options.set_value("play", "truck", _selected_profile)
	_options.set_value("play", "sound", controls.sound_enabled)
	_options.set_value("play", "cab", camera_rig.in_cab)
	_options.set_value("play", "music", _radio.enabled)
	_options.set_value("play", "ghost", ghost_enabled)
	_options.set_value("play", "hints", hints_enabled)
	if _options.save(options_path) != OK:
		push_warning("Could not save ForkLeft options.")


func _answer_rush(accept: bool) -> void:
	if shift != null and phase == Phase.RUNNING and shift.answer_rush(accept):
		_update_hud()


## Paints the rush load's pickup and bay in their own node, so a restart can take them away.
func _show_added_load(index: int) -> void:
	feedback.set_loads(shift.loads)
	var markers := _markers
	_markers = Node3D.new()
	_markers.name = "RushMarkers"
	markers.add_child(_markers)
	var paint := Kit.Builder.new()
	_mark_load(paint, index)
	paint.build(_markers, "Paint", false, true)
	_markers = markers


## Shows the ring and sign on the misplaced load once the truck has found it.
func _show_found_load(_index: int) -> void:
	var found := _markers.get_node_or_null("MisplacedFound") as Node3D if _markers != null else null
	if found != null:
		found.show()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	if shift != null and phase == Phase.RUNNING and shift.rush_pending() \
			and event.physical_keycode in [KEY_Y, KEY_N]:
		_answer_rush(event.physical_keycode == KEY_Y)
		get_viewport().set_input_as_handled()
		return
	if phase != Phase.READY and event.physical_keycode not in [KEY_ENTER, KEY_KP_ENTER]:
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
		KEY_7:
			select_job(JobHUD.SWITCHBACK)
		KEY_8:
			select_job(JobHUD.FORK_FIT)
		KEY_9:
			select_job(JobHUD.PAID_SHIFT)
		KEY_T:
			cycle_truck()
		KEY_ENTER, KEY_KP_ENTER:
			if career == null or phase != Phase.READY or not hud.advance_dispatch_page():
				start_or_restart()
		_:
			return
	get_viewport().set_input_as_handled()


func select_job(index: int) -> void:
	if career != null:
		return
	if shift != null and phase == Phase.RUNNING:
		return
	if from_main_menu and JobHUD.mode_for_job(index) != JobHUD.mode_for_job(entry_job):
		return
	if index >= 0 and index < jobs.size() and (index != job_index or _pending_job >= 0):
		_pending_job = index
		_pending_start = false


func start_or_restart() -> void:
	if not order.is_empty():
		if phase == Phase.FINISHED:
			_exit_story()
		elif get_tree().paused:
			restart_story()
		return
	if shift != null and phase != Phase.READY:
		if phase == Phase.FINISHED:
			_return_to_dispatch()
		elif _orientation != null and get_tree().paused:
			_restart_orientation()
		return
	if _pending_job < 0:
		if career != null:
			if career.error != OK:
				return
			if career.can_pass_day():
				if career.pass_day() == OK:
					_pick_contract(_dispatch_contract())
					_pending_job = job_index
					_save_notice = ""
				else:
					_save_notice = "Could not open the next day. Try again."
					_update_hud()
				return
			if not career.can_book(_contract_id):
				return
			if career.accept(_contract_id, true, true) != OK:
				_save_notice = "Could not save the contract. Try again."
				_update_hud()
				return
			_save_notice = ""
			_shift_day = career.day()
		_pending_job = job_index
		_pending_start = true
		_set_paused(false)


func select_truck(index: int) -> void:
	if career != null or job_index == JobHUD.FORK_FIT or _pending_job == JobHUD.FORK_FIT:
		return
	if shift != null and phase == Phase.RUNNING:
		return
	var job := jobs[_pending_job if _pending_job >= 0 else job_index]
	if index in trucks_for(job) and index != profile_for(job):
		_pending_profile = index
		_pending_start = false


func cycle_truck() -> void:
	var job := jobs[_pending_job if _pending_job >= 0 else job_index]
	var trucks := trucks_for(job)
	if trucks.size() > 1:
		select_truck(trucks[(trucks.find(profile_for(job)) + 1) % trucks.size()])


## Trucks that can run `job`: the course's medal list for a trial, the two starter trucks for a lesson.
func trucks_for(job: Dictionary) -> Array[int]:
	var trucks: Array[int] = []
	if job.has("truck"):
		trucks.append(job.truck)
	elif MEDAL_TIMES.has(job.get("id", "")):
		trucks.assign(MEDAL_TIMES[job.id].keys())
	else:
		trucks.assign([Truck.COUNTERBALANCE, Truck.COMPACT])
	return trucks


## The selected truck when it fits `job`, otherwise the first one that does.
func profile_for(job: Dictionary) -> int:
	var trucks := trucks_for(job)
	return _selected_profile if _selected_profile in trucks else trucks[0]


func _physics_process(delta: float) -> void:
	if _pending_job >= 0 or _pending_profile >= 0:
		var next_job := _pending_job if _pending_job >= 0 else job_index
		var start_now := _pending_start
		_pending_job = -1
		_pending_start = false
		if _pending_profile >= 0:
			_selected_profile = _pending_profile
			_pending_profile = -1
			_save_options()
		_reset_job(next_job, start_now)
		return
	if phase != Phase.RUNNING:
		if phase == Phase.FINISHED and _is_yard() and shift == null and rival.finish_time != _reported_rival_time:
			_update_hud()
		return
	if controls.lift != 0.0 or controls.tilt != 0.0 or controls.reach != 0.0 \
			or controls.fork_shift != 0.0 or controls.fork_spread != 0.0:
		if _is_shop():
			Props.wake_near(shop.equipment, truck.global_position)
		else:
			_active_layout().wake_props_near(truck.global_position)
		if pallet.sleeping and pallet.global_position.distance_squared_to(truck.global_position) < 9.0:
			pallet.sleeping = false
		if _contract_props != null:
			Props.wake_near(_contract_props, truck.global_position)
		if shift != null:
			shift.wake_near(truck.global_position)
	if _is_yard() and shift == null and (rival.lift != 0.0 or rival.tilt != 0.0):
		yard.wake_props_near(rival.truck.global_position)
	_crossing_wait = work_venue != null and work_venue.update_crossing(delta, truck.position, truck.blue_spot)
	var shift_delta := minf(delta, maxf(0.0, shift.contract.deadline - elapsed)) if shift != null else delta
	elapsed += shift_delta
	var job := jobs[job_index]
	var unstable: bool = truck.is_tipped()
	_unstable_for = _unstable_for + delta if unstable else 0.0
	if _unstable_for > 0.65 or truck.position.y < -1.0:
		if not order.is_empty():
			if order.get("sandbox", false):
				restart_story()
			elif worksite == null or not worksite.recover():
				_set_paused(true)
			_unstable_for = 0.0
			return
		if _orientation != null:
			_restart_orientation()
		elif shift != null:
			_finish_shift("Truck tipped")
		else:
			_recover("Truck tipped")
		return
	if shift != null:
		if _dock_stamp >= 0 and elapsed < shift.contract.deadline:
			_advance_dock_stamp(shift_delta)
		if order.get("sandbox", false):
			_update_hud()
			return
		var reason := shift.advance(mast, shift_delta, elapsed)
		if _orientation != null:
			if _orientation.advance(shift_delta, controls, truck, mast, shift.loads[0], _contract.drops[0], shift.delivered):
				controls.highlight = _orientation.control()
			if _orientation.done():
				_finish_orientation()
			elif reason in ["No freight remaining", "Time is up"]:
				_restart_orientation()
			else:
				_update_hud()
			return
		if career != null or company_owner != null:
			_check_hints(shift_delta)
		if company_owner != null and reason.is_empty():
			_save_progress()
		if reason.is_empty():
			_update_hud()
		else:
			_finish_shift(reason)
		return
	if is_trial():
		if elapsed >= _next_sample:
			_recording.append_array(TrialGhost.capture(elapsed, truck, mast, pallet))
			_next_sample += TrialGhost.INTERVAL
		_update_ghost()
	if job.get("reverse_only", false):
		_check_finish(_parked_in(job.bay), delta)
		return
	if job.get("teach", "") == "drive_lock":
		if _lesson_step == 0 and controls.drive_locked():
			_lesson_step = 1
		elif _lesson_step == 1 and not controls.drive_locked():
			_lesson_step = 2
		_check_finish(_lesson_step == 2 and controls.parking_brake and _parked_in(job.bay), delta)
		return
	_check_crossing(job)
	var pickup: Vector3 = job.pickup
	if not collected and pallet.position.y > pickup.y + 0.10 and (mast.fork_contacts(pallet) or pallet.container_locked):
		collected = job_index != JobHUD.FORK_FIT or _fork_fit_adjustment().is_empty()
	var centre_x := Yard.CENTRE if _is_yard() else (Contracts.TIMBER_X if _is_timber_yard() else 0.0)
	var outside := pallet.position.y < -0.5 or absf(pallet.position.x - centre_x) > 10.5 or absf(pallet.position.z) > 11.5
	if work_venue != null:
		outside = not Venues.contains_freight(work_venue.venue, pallet.position)
	elif not (_is_yard() or _is_timber_yard()):
		outside = not ReceivingShell.contains_freight(pallet.position)
	if outside:
		_recover("Load lost")
		return
	if pallet.cargo_damaged:
		_recover("Load damaged")
		return
	if pallet.global_basis.y.y < 0.5 and pallet.linear_velocity.length() < 0.10 and pallet.angular_velocity.length() < 0.18:
		_recover("Load overturned")
		return

	if job.get("teach", "") == "stamp":
		var at_bay := collected and _ready_to_deliver(job.bay)
		_lesson_settled = _lesson_settled + delta if at_bay else 0.0
		if not at_bay:
			_lesson_stamped = false
		if _dock_stamp >= 0:
			_advance_dock_stamp(delta)
		_check_finish(at_bay and _lesson_stamped, delta)
		return
	_check_finish(collected and _ready_to_deliver(job.bay), delta)


## Shows each first-time hint once per career slot, the first time its mechanic comes up.
func _check_hints(delta: float) -> void:
	if order.get("mission") == 1 or not hints_enabled or not controls.driving_enabled:
		return
	if elapsed >= Hints.START_DELAY:
		for key: String in Hints.AT_START:
			if key in _shift_mechanics:
				_show_hint(key)
	if _crossing_wait or (_is_paid_yard() and yard.crossing.contract_warning_at(truck.position, truck.linear_velocity)):
		_show_hint("traffic")
	if shift.next_stamp() >= 0:
		_show_hint("stamp")
	var cruising := absf(controls.drive) > 0.5 and truck.linear_velocity.length() > 1.0
	_drive_held = _drive_held + delta if cruising else 0.0
	if _drive_held >= Hints.DRIVE_LOCK_AFTER:
		_show_hint("drive_lock")


func _show_hint(key: String) -> void:
	var owner_save := company_owner if company_owner != null else career
	if _hints_shown.has(key) or owner_save.hint_seen(key):
		return
	_hints_shown[key] = true
	owner_save.mark_hint(key)
	shift.hint(Hints.text(key))
	if not Hints.lesson(key).is_empty():
		hud.show_practise(Hints.lesson(key))


func _can_stamp() -> bool:
	return phase == Phase.RUNNING and not get_tree().paused and _dock_stamp < 0 and _stamp_pending() \
		and _dock_parked()


## A delivered load waits for its manifest stamp: the shift's next one, or the stamp lesson's load.
func _stamp_pending() -> bool:
	if shift != null:
		return shift.next_stamp() >= 0
	return jobs[job_index].get("teach", "") == "stamp" and _lesson_settled >= SETTLE_TIME and not _lesson_stamped


## The contract whose Check-in is in use. Practice uses Cedar's D2.
func _check_in_site() -> Dictionary:
	return _contract if shift != null else {}


## What the truck still needs at Check-in before it can stamp, or "" while it is elsewhere.
func _check_in_prompt() -> String:
	if _dock_stamp >= 0:
		return "Stamping manifest · %d s" % ceili(_dock_stamp_left)
	if not Venues.check_in(_check_in_site()).has_point(Vector2(truck.position.x, truck.position.z)):
		return ""
	if truck.global_basis.z.z <= 0.94:
		return "Back into Check-in"
	if mast.height > 0.14:
		return "Lower the forks"
	if not controls.parking_brake:
		return "Set parking brake"
	if _dock_parked():
		return "Manifest ready"
	return ""


func _dock_parked() -> bool:
	return Venues.check_in(_check_in_site()).has_point(Vector2(truck.position.x, truck.position.z)) \
		and controls.parking_brake and mast.height <= 0.14 and truck.grounded \
		and truck.global_basis.z.z > 0.94 and truck.global_basis.y.y > 0.97 \
		and truck.linear_velocity.length() < 0.10 \
		and truck.angular_velocity.length() < 0.13


func _start_dock_stamp() -> void:
	if not _can_stamp():
		return
	_dock_stamp = shift.next_stamp() if shift != null else 0
	_dock_stamp_left = DOCK_STAMP_STAND_UP if truck.profile_index == Truck.STAND_UP else DOCK_STAMP_SEATED
	controls.driving_enabled = false
	controls.clear_held()
	_operator_onboard = _operator.transform
	_operator.reparent(self, false)
	_operator.global_transform = Transform3D(Basis(Vector3.UP, PI), Venues.check_in_desk(_check_in_site()) + Vector3.FORWARD * 0.39)
	_operator.look_back(false)
	_operator.stand()
	camera_rig.check_in_desk = Venues.check_in_desk(_check_in_site())
	camera_rig.operator_off_truck = true
	_update_hud()


func _advance_dock_stamp(delta: float) -> void:
	var ready := shift.stamp_ready(_dock_stamp) if shift != null else _stamp_pending()
	if not _dock_parked() or not ready:
		_board_after_stamp(true)
		return
	_dock_stamp_left -= delta
	if _dock_stamp_left <= 0.0:
		if shift != null:
			shift.stamp(_dock_stamp)
		else:
			_lesson_stamped = true
		_board_after_stamp(true)


func _board_after_stamp(resume := false) -> void:
	if _dock_stamp < 0:
		return
	_dock_stamp = -1
	_operator.reparent(truck.get_node("TruckArt"), false)
	_operator.transform = _operator_onboard
	_operator.seat(truck.profile_index)
	camera_rig.operator_off_truck = false
	if resume:
		controls.driving_enabled = true
		controls.clear_held()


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
	return Delivery.is_ready(pallet, mast, bay, jobs[job_index].get("bay_half", BAY_HALF))


## Adds the course's penalty once each time the truck rolls onto the crossing while staff are on it.
func _check_crossing(job: Dictionary) -> void:
	var cost: float = job.get("crossing_penalty", 0.0)
	if cost <= 0.0 or work_venue == null:
		return
	var at := work_venue.to_local(truck.global_position)
	var on_crossing := Venues.PINE_CROSSING.grow(0.5).has_point(Vector2(at.x, at.z))
	if _crossing_wait and on_crossing and truck.linear_velocity.length() > 0.3:
		if not _crossing_fault:
			_crossing_fault = true
			penalty += cost
			feedback.play_cue(Sound.CAUTION)
	elif not on_crossing:
		_crossing_fault = false


## Swaps the practice pallet for the course's own load on a site course, and back again.
func _prepare_trial_load(job: Dictionary, profile: int) -> void:
	var cargo := {}
	if job_index != JobHUD.PAID_SHIFT and job.has("cargo"):
		cargo = job.cargo.get(profile, job.cargo.default)
	if _trial_load != null and (cargo != _trial_cargo or _trial_load.cargo_damaged):
		remove_child(_trial_load)
		_trial_load.queue_free()
		_trial_load = null
	_trial_cargo = cargo
	if not cargo.is_empty() and _trial_load == null:
		_trial_load = PALLET_SCENE.instantiate() as Pallet
		_trial_load.name = "TrialLoad"
		_trial_load.contract_stock = true
		_trial_load.cargo_kind = cargo.get("cargo_kind", "")
		_trial_load.timber_bundle = cargo.get("timber", false)
		_trial_load.steel_stillage = cargo.get("steel", false)
		_trial_load.load_centre = cargo.get("load_centre", 0.80)
		_trial_load.cargo_colour = cargo.get("cargo_colour", Kit.INK_LIGHT if _trial_load.steel_stillage else Kit.CARTON)
		_trial_load.freeze = true
		add_child(_trial_load)
	pallet = _trial_load if _trial_load != null else _practice_pallet
	if pallet != _practice_pallet:
		_practice_pallet.visible = false
		_practice_pallet.collision_layer = 0
		_practice_pallet.collision_mask = 0
		_reset_body(_practice_pallet, Vector3(0, -20, 0), true)


func _fork_fit_adjustment() -> String:
	if mast.half_spacing > FIT_HALF_SPACING + 0.025:
		return "Narrow the forks"
	if mast.half_spacing < FIT_HALF_SPACING - 0.025:
		return "Widen the forks"
	if mast.side_shift < FIT_OFFSET - 0.025:
		return "Shift the forks right"
	if mast.side_shift > FIT_OFFSET + 0.025:
		return "Shift the forks left"
	return ""


func _reset_job(index: int, start_now: bool) -> void:
	_board_after_stamp()
	var changed: bool = _markers == null or index != job_index or (shift != null and shift.contract.id != _contract_id)
	job_index = index
	var job := jobs[index]
	var profile: int = profile_for(job)
	if index == JobHUD.PAID_SHIFT and career != null and career.error == OK:
		profile = career.truck()
		if career.accepted() == _contract_id and not _contract_id.is_empty():
			profile = career.quote(_contract_id).get("truck", profile)
		if _orientation != null:
			profile = Truck.STARTER
	if not order.is_empty():
		profile = order.profile
	truck.apply_profile(profile)
	_apply_kit(profile)
	_reset_layout(start_now)
	_prepare_trial_load(job, profile)
	if shift != null:
		remove_child(shift)
		shift.queue_free()
		shift = null
	if index == JobHUD.PAID_SHIFT:
		shift = PaidShift.new()
		if order.has("quote"):
			shift.quote = order.quote
		shift.name = "PaidShift"
		shift.contract = _contract
		if career != null and career.error == OK and career.accepted() == _contract_id:
			shift.quote = career.quote(_contract_id)
		add_child(shift)
		shift.notice_posted.connect(_play_notice)
		shift.load_added.connect(_show_added_load)
		shift.load_found.connect(_show_found_load)
		shift.prepare(start_now)
	if changed:
		_build_markers(job)
	else:
		# A restart drops the rush load's paint and hides the misplaced load's ring again.
		var rush := _markers.get_node_or_null("RushMarkers")
		if rush != null:
			_markers.remove_child(rush)
			rush.queue_free()
		var found := _markers.get_node_or_null("MisplacedFound") as Node3D
		if found != null:
			found.hide()
	if _contract_props != null:
		Props.reset(_contract_props, start_now)
	controls.driving_enabled = start_now
	controls.parking_brake = false
	var has_load := _has_load(job)
	controls.fork_controls = has_load
	controls.clear_held()
	mast.reset()
	if _orientation != null:
		mast.height = OrientationSteps.START_HEIGHT
		mast._update_shapes()
	var start: Vector3 = _contract.get("start", START) if shift != null else job.get("start", START)
	start.y = Truck.PROFILES[profile].get("ride_height", start.y)
	Delivery.reset_body(truck, start, not start_now, _contract.get("heading", 0.0) if shift != null else job.get("heading", 0.0))
	truck.reset_wheel_pose()
	var pickup: Vector3 = job.get("pickup", Vector3.ZERO)
	var single_load := has_load and shift == null
	pallet.set_narrow_slots(index == JobHUD.FORK_FIT)
	pallet.mass = _trial_cargo.get("mass", job.get("mass", Truck.PROFILES[truck.profile_index].warehouse_load))
	pallet.visible = single_load
	pallet.collision_layer = 4 if single_load else 0
	pallet.collision_mask = 31 if single_load else 0
	_reset_body(pallet, pickup + Vector3.UP * 0.002, not start_now or not single_load)
	pallet.tine_contact = false
	pallet.tine_truck = null
	feedback.set_loads(shift.loads if shift != null else [pallet])
	if _orientation != null:
		_orientation.begin(truck)
	controls.highlight = _orientation.control() if _orientation != null and start_now else ""
	_shift_mechanics.clear()
	if shift != null:
		_shift_mechanics = Hints.mechanics(_contract)
	if shift != null and Truck.PROFILES[profile].get("reach", 0.0) > 0.0 and "reach" not in _shift_mechanics:
		_shift_mechanics.append("reach")
	_drive_held = 0.0
	_hints_shown.clear()
	_lesson_step = 0
	_lesson_settled = 0.0
	_lesson_stamped = false
	hud.show_practise("")
	var scenery: Array[Node] = []
	if work_venue != null:
		scenery = work_venue.equipment.get_children()
	elif _is_timber_yard():
		scenery = timber_yard.equipment.get_children()
	elif not _is_yard():
		scenery = shop.equipment.get_children() if _is_shop() else warehouse.sound_props()
		if _contract_props != null:
			scenery.append_array(_contract_props.get_children())
	var outdoor_sound := Vector3.INF
	if _is_timber_yard():
		outdoor_sound = timber_yard.to_global(TimberYard.SHED)
	elif _is_paid_yard():
		outdoor_sound = Yard.SHED
	var extractor := MachineShop.EXTRACTOR if _is_shop() else Vector3.INF
	var doorway := Vector3.INF
	var indoors := not (_is_yard() or _is_timber_yard())
	if work_venue != null:
		match work_venue.venue:
			Venues.PINE: doorway = work_venue.to_global(Vector3(0, 0, 13.5))
			Venues.RIVERBEND:
				outdoor_sound = work_venue.to_global(Vector3(8.3, 0, -1.2))
				indoors = false
			Venues.NORTHLINE: extractor = work_venue.to_global(Vector3(8.6, 2.7, -13.5))
			Venues.FOUNDRY: doorway = work_venue.to_global(Vector3(4.35, 0, -7.0))
			Venues.MERIDIAN: extractor = work_venue.to_global(Vector3(-3.0, 2.2, 0))
			Venues.GRANITE, Venues.REDSTONE, Venues.PORT_MASON:
				indoors = false
				var source := Venues.obstacles(work_venue.venue)[0].get_center()
				outdoor_sound = work_venue.to_global(Vector3(source.x, 1.0, source.y))
	feedback.set_site(indoors, scenery, outdoor_sound, extractor, _is_timber_yard(), doorway)
	for prop: Node in scenery:
		if prop is RackFrame and not prop.struck.is_connected(_warn_rack):
			prop.struck.connect(_warn_rack)
			prop.supports_broken.connect(_warn_rack_fall)
	_crossing_wait = false
	_settlement_saved = false
	phase = Phase.RUNNING if start_now else Phase.READY
	elapsed = 0.0
	collected = false
	_settled_for = 0.0
	_unstable_for = 0.0
	_recovery_message = ""
	_new_best = false
	_reported_rival_time = 0.0
	_run_medal = MedalArt.NONE
	penalty = 0.0
	_crossing_fault = false
	_recording.clear()
	_next_sample = 0.0
	ghost.samples = PackedFloat32Array()
	if is_trial():
		ghost.samples = TrialGhost.load_run(ghost_path(job.id, profile))
		if ghost.has_run():
			ghost.build(truck, mast, pallet, _operator_profile)
			ghost.show_at(0.0)
	_update_ghost()
	if not order.is_empty():
		_first_lift = false
		_saved_count = 0
		if _resume_order and order.has("checkpoint"):
			var point: Dictionary = order.checkpoint
			shift.restore_progress(point)
			elapsed = point.elapsed
			_saved_count = shift.delivered
			truck.global_transform = point.truck
			truck.reset_physics_interpolation()
		_resume_order = false
		story_started.emit()
	_update_hud()


func _warn_shift(kind: String, severity := 1.0) -> void:
	if shift != null and phase == Phase.RUNNING and controls.driving_enabled:
		shift.warn(kind, severity)


func _warn_rack(_frame: RigidBody3D) -> void:
	_warn_shift("rack")


## Knocking a rack's supports out is the hardest contact there is.
func _warn_rack_fall(_frame: RigidBody3D, _feet: Array[CollisionShape3D], _direction: Vector3) -> void:
	_warn_shift("rack", 10.0)


func _play_notice(kind: PaidShift.Notice) -> void:
	match kind:
		PaidShift.Notice.GOOD:
			feedback.play_cue(Sound.CHIME)
		PaidShift.Notice.WARNING:
			feedback.play_cue(Sound.CAUTION)


func _reset_body(body: RigidBody3D, location: Vector3, hold: bool) -> void:
	Delivery.reset_body(body, location, hold)


func _reset_layout(start_now: bool) -> void:
	var in_yard := _is_yard()
	var in_shop := _is_shop()
	var in_timber := _is_timber_yard()
	var layout := _layout_contract()
	var venue: String = layout.get("venue", "")
	var layout_id: String = _contract_id if job_index == JobHUD.PAID_SHIFT else layout.get("id", "")
	if work_venue != null and (venue != work_venue.venue or work_venue.contract.get("id", "") != layout_id):
		if is_instance_valid(_markers) and _markers.get_parent() == work_venue:
			work_venue.remove_child(_markers)
			_markers.queue_free()
			_markers = null
		remove_child(work_venue)
		work_venue.queue_free()
		work_venue = null
	if not venue.is_empty():
		if work_venue == null:
			work_venue = WorkVenue.new()
			work_venue.name = "WorkVenue"
			work_venue.venue = venue
			work_venue.contract = layout
			work_venue.position.x = Venues.SITES[venue].x
			add_child(work_venue)
		work_venue.reset(start_now)
	warehouse.visible = not (in_yard or in_shop or in_timber or work_venue != null)
	if in_timber and timber_yard == null:
		timber_yard = TimberYard.new()
		timber_yard.name = "TimberYard"
		timber_yard.position.x = Contracts.TIMBER_X
		add_child(timber_yard)
	if timber_yard != null:
		timber_yard.visible = in_timber
		Props.reset(timber_yard.equipment, in_timber and start_now)
	var high_bay: bool = job_index == JobHUD.PAID_SHIFT and _contract.get("high_bay", false)
	warehouse.set_high_bay(high_bay, _contract.pickups if high_bay else [])
	warehouse.reset_props(warehouse.visible and start_now, jobs[job_index].get("switchback", false))
	if in_shop and shop == null:
		shop = MachineShop.new()
		shop.name = "MachineShop"
		shop.position.x = Contracts.SHOP_X
		add_child(shop)
	if shop != null:
		shop.visible = in_shop
		Props.reset(shop.equipment, in_shop and start_now)
	if in_yard and yard == null:
		yard = Yard.new()
		yard.name = "Workyard"
		yard.contract_site = _is_paid_yard()
		add_child(yard)
		if not yard.contract_site:
			rival = Rival.new()
			rival.name = "Rival"
			rival.crossing = yard.crossing
			yard.add_child(rival)
	if yard != null:
		yard.visible = in_yard
		yard.set_rough_apron(_is_paid_yard() and _contract.get("rough_yard", false))
		yard.reset_props(in_yard and start_now)
		yard.crossing.reset(in_yard and start_now)
		if rival != null:
			rival.reset(in_yard and start_now)
	_reset_holt(start_now)
	_apply_condition()


## Night lighting for night shifts and rain for rain shifts: sky, site, truck lights, wet ground
## and the rain loop. Everything else is a dry day shift.
func _apply_condition() -> void:
	var paid := job_index == JobHUD.PAID_SHIFT and _orientation == null
	var night := paid and JobBoard.is_night(_contract)
	var rain := paid and JobBoard.is_rain(_contract)
	var environment: Environment = $WorldEnvironment.environment
	var points: Array = _contract.pickups + _contract.drops if night else []
	OutdoorSky.clear(environment)
	Rain.clear(environment, $Sun, camera_rig.camera)
	NightLighting.apply(environment, $Sun, _active_layout(), JobBoard.site_of(_contract), points, night)
	if paid:
		RoadPlates.apply(_active_layout(), JobBoard.site_of(_contract), _contract.pickups, _contract.drops,
			hash(_contract_id), rain)
	else:
		RoadPlates.clear(_active_layout())
	if rain:
		Rain.apply(environment, $Sun, _active_layout(), camera_rig.camera, _contract.pickups, _contract.drops,
			hash(_contract_id), night)
	if _is_yard() or _is_timber_yard() or (work_venue != null and work_venue.venue in [
			Venues.RIVERBEND, Venues.GRANITE, Venues.REDSTONE, Venues.PORT_MASON]):
		OutdoorSky.apply(environment, night, rain)
	feedback.rain = rain
	var blue: bool = "blue_spot" in _kit.upgrades
	if night or blue or truck.has_node(NodePath(TruckLights.NODE)):
		TruckLights.of(truck).set_lit(night, true, blue)
	if holt != null:
		TruckLights.of(holt.truck).set_lit(night, false)


## Fits the upgrades and paint of the truck in use. Only owned trucks on a paid shift have any.
func _apply_kit(profile: int) -> void:
	_kit = {"upgrades": [], "paint": 0, "condition": 100}
	if job_index == JobHUD.PAID_SHIFT and _orientation == null and career != null and career.error == OK:
		_kit = career.truck_kit(profile)
	if order.has("kit"):
		_kit = order.kit
	var fitted: Array = _kit.upgrades
	var grip := "grip_tires" in fitted
	truck.wet_grip = Truck.GRIP_TIRES_WET if grip else 1.0
	truck.loose_grip = Truck.GRIP_TIRES_LOOSE if grip else 1.0
	truck.blue_spot = "blue_spot" in fitted
	feedback.quiet_drive = "quiet_drive" in fitted
	mast.lift_scale = Economy.wear_lift(_kit.condition)
	FleetTrim.apply(truck, profile, _kit)
	var laser := truck.get_node_or_null(NodePath(ForkLaser.NODE))
	if "fork_laser" in fitted and laser == null:
		ForkLaser.of(truck)
	elif "fork_laser" not in fitted and laser != null:
		truck.remove_child(laser)
		laser.queue_free()
	_fit_fork_camera()


## The fork camera is there only in cab view on a truck that has it.
func _fit_fork_camera() -> void:
	var fitted: bool = camera_rig.in_cab and "fork_camera" in _kit.upgrades
	var current := truck.get_node_or_null(NodePath(ForkCamera.NODE))
	if fitted and current == null:
		# It starts hidden; the HUD update shows it during an active shift.
		current = ForkCamera.of(truck)
		if is_node_ready():
			_update_hud()
	elif not fitted and current != null:
		truck.remove_child(current)
		current.queue_free()
		current = null
	if current != null:
		_place_fork_camera(current)


## The picture sits on the left, above Steer and the warning strip over it, clear of the
## shift panel at the top.
func _place_fork_camera(camera: Node3D) -> void:
	var steer: Rect2 = controls._regions.get("steer", Rect2())
	var unit: float = controls._control_scale
	var height := (ForkCamera.SHOWN_SIZE.y + 6.0) * unit
	camera.place(Vector2(steer.position.x, steer.position.y - 38.0 * unit - height), unit)


func _reset_holt(start_now: bool) -> void:
	var crew: bool = job_index == JobHUD.PAID_SHIFT and _contract.get("two_crew", false)
	var site := JobBoard.site_of(_contract)
	if holt != null and (not crew or holt.get_meta("site") != site):
		remove_child(holt)
		holt.queue_free()
		holt = null
	if not crew:
		return
	if holt == null:
		var layout: Dictionary = Holt.CREW_SITES[site]
		holt = Rival.new()
		holt.name = "Holt"
		holt.crew = true
		holt.time_limit = INF
		holt.start = layout.start
		holt.plan = layout.plan.duplicate(true)
		holt.blocker = truck
		holt.crossing = yard.crossing if _is_paid_yard() else null
		holt.set_meta("site", site)
		add_child(holt)
	holt.pause = Holt.pause(_contract, site)
	holt.reset(start_now)


func _is_yard() -> bool:
	return _is_paid_yard() or jobs[job_index].get("yard", false)


func _is_paid_yard() -> bool:
	return job_index == JobHUD.PAID_SHIFT and _contract.get("yard", false)


func _is_shop() -> bool:
	return job_index == JobHUD.PAID_SHIFT and _contract.get("shop", false)


func _is_timber_yard() -> bool:
	return _layout_contract().get("timber_yard", false)


## The contract whose site is on screen: the shift's on a paid shift, a site course's own, or none.
func _layout_contract() -> Dictionary:
	if job_index == JobHUD.PAID_SHIFT:
		return _contract
	return jobs[job_index].get("site", {})


func _active_layout() -> Node3D:
	if work_venue != null:
		return work_venue
	if _is_timber_yard():
		return timber_yard
	if _is_shop():
		return shop
	return yard if _is_yard() else warehouse


## The shown and saved time for a run: time on the clock plus any crossing penalty.
func run_time() -> float:
	return elapsed + penalty


func _finish() -> void:
	var job := jobs[job_index]
	var time := run_time()
	if not job.get("lesson", false):
		var id: String = job.id
		var slot := _slot(id, truck.profile_index)
		var course_best := float(_best.get_value("times", id, 0.0))
		if course_best <= 0.0 or time < course_best:
			_best.set_value("times", id, time)
		var previous := float(_best.get_value("truck_times", slot, 0.0))
		_new_best = previous <= 0.0 or time < previous
		if _new_best:
			_best.set_value("truck_times", slot, time)
		_run_medal = medal_for(id, truck.profile_index, time)
		if _run_medal > best_medal(id, truck.profile_index):
			_best.set_value("medals", slot, _run_medal)
		if _best.save(best_path) != OK:
			push_warning("Could not save ForkLeft best time.")
		if _new_best:
			_recording.append_array(TrialGhost.capture(elapsed, truck, mast, pallet))
			if TrialGhost.save_run(ghost_path(id, truck.profile_index), _recording) != OK:
				push_warning("Could not save ForkLeft ghost.")
	phase = Phase.FINISHED
	_stop_driving()


static func _has_load(job: Dictionary) -> bool:
	return not (job.get("reverse_only", false) or job.get("no_load", false))


func is_trial() -> bool:
	return shift == null and not jobs[job_index].get("lesson", false)


static func medal_for(id: String, profile: int, time: float) -> int:
	var targets := medal_targets(id, profile)
	if targets.is_empty() or time <= 0.0:
		return MedalArt.NONE
	for index: int in targets.size():
		if time <= targets[index]:
			return MedalArt.GOLD - index
	return MedalArt.NONE


## Gold, silver and bronze times for a course and truck, or none when the truck doesn't run it.
static func medal_targets(id: String, profile: int) -> Array:
	return MEDAL_TIMES.get(id, {}).get(profile, [])


func best_medal(id: String, profile: int) -> int:
	return int(_best.get_value("medals", _slot(id, profile), MedalArt.NONE))


func best_time(id: String, profile: int) -> float:
	return float(_best.get_value("truck_times", _slot(id, profile), 0.0))


func ghost_path(id: String, profile: int) -> String:
	return "%s_ghosts/%s.ghost" % [best_path.get_basename(), _slot(id, profile)]


func _slot(id: String, profile: int) -> String:
	return "%s_%d" % [id, profile]


## Files from before medals only hold one time per course. It counts for both trucks of the time,
## the Counterbalance and the Compact. Files from an older medal table get their medals worked out
## again from the best times, keeping any better medal already saved.
func _seed_medals() -> void:
	var table := int(_best.get_value("file", "medals", 0))
	if table >= MEDAL_TABLE:
		return
	for id: String in MEDAL_TIMES:
		var time := float(_best.get_value("times", id, 0.0))
		for profile: int in MEDAL_TIMES[id]:
			var slot := _slot(id, profile)
			if table < 1 and time > 0.0 and profile < Truck.STARTER and best_time(id, profile) <= 0.0:
				_best.set_value("truck_times", slot, time)
			var best := best_time(id, profile)
			if best > 0.0:
				_best.set_value("medals", slot, maxi(best_medal(id, profile), medal_for(id, profile, best)))
	_best.set_value("file", "medals", MEDAL_TABLE)
	if FileAccess.file_exists(best_path) and _best.save(best_path) != OK:
		push_warning("Could not save ForkLeft medals.")


func _update_ghost() -> void:
	var running := phase == Phase.RUNNING or phase == Phase.FINISHED
	if is_trial() and ghost.has_run() and phase == Phase.RUNNING:
		ghost.show_at(elapsed)
	ghost.update_visibility(ghost_enabled and running and is_trial(), camera_rig.camera, camera_rig.in_cab)


func _medal_tally() -> Array[int]:
	var tally: Array[int] = [0, 0, 0]
	for id: String in MEDAL_TIMES:
		for truck_index: int in MEDAL_TIMES[id]:
			var medal := best_medal(id, truck_index)
			if medal > MedalArt.NONE:
				tally[MedalArt.GOLD - medal] += 1
	return tally


## Every course and truck pairing that can earn a medal.
static func medal_slots() -> int:
	var slots := 0
	for id: String in MEDAL_TIMES:
		slots += MEDAL_TIMES[id].size()
	return slots


func _clock_out_shift() -> void:
	if not order.is_empty():
		if company_owner == null:
			_exit_story()
		elif order.mission == 1 and not order.get("extra", false) and not order.replay:
			if company_owner.leave_story(true) == OK:
				_exit_story()
		else:
			_finish_shift("Clocked out")
		return
	if _orientation != null and phase == Phase.RUNNING:
		if career.finish_orientation(0) != OK:
			return
		_end_orientation()
		_pending_job = JobHUD.PAID_SHIFT
		_pending_start = false
		_set_paused(false)
		return
	if shift != null and phase == Phase.RUNNING:
		_finish_shift("Clocked out")


func _finish_shift(reason: String) -> void:
	_board_after_stamp()
	var holt_result := {}
	if holt != null:
		holt.halt()
		holt_result = {"loads": holt.delivered, "time": holt.finish_time}
	shift.settle(reason, elapsed, mast, holt_result)
	if _is_paid_yard():
		yard.crossing.halt()
	if not order.is_empty():
		phase = Phase.FINISHED
		_set_paused(false)
		controls.driving_enabled = false
		controls.clear_held()
		controls.hide()
		if order.has("challenge"):
			load("res://scripts/challenges.gd").record(self, order)
		shift.invoice.drops = shift.drops
		shift.invoice.base_complete = shift.base_complete()
		if worksite != null and shift.base_complete():
			worksite.finish()
		_ending = true
		hud.hide()
		_save_story()
		var watch := shift.base_complete() and not bool(_options.get_value("play", "Reduced motion", false))
		get_tree().create_timer(1.5 if watch else 0.2).timeout.connect(_exit_story)
		return
	_save_settlement()
	phase = Phase.FINISHED
	_set_paused(false)
	_stop_driving()


func _save_settlement() -> bool:
	if career == null or _settlement_saved:
		return true
	_settlement_saved = career.settle(_contract_id, _shift_day, shift.invoice) == OK
	if _settlement_saved:
		shift.invoice = career.pending_invoice()
	_save_notice = "" if _settlement_saved else "Could not save this invoice. Try again."
	return _settlement_saved


func _recover(message: String) -> void:
	_board_after_stamp()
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


func _update_delivery_helpers(status: JobHUD.Status, objective: String) -> void:
	var index := shift.objective_load
	controls.highlight = ""
	if status != JobHUD.Status.ACTIVE or index < 0:
		hud.clear_bay()
		if is_instance_valid(_bay_edges):
			_bay_edges.hide()
		return
	var bay: Vector3 = shift.contract.drops[index]
	var load := shift.loads[index]
	var gap := (load.position - bay) * Vector3(1, 0, 1)
	var carrying := shift.delivering or (_opening_delivery and _first_lift)
	hud.point_to_bay(camera_rig.camera, bay, shift.contract.numbers[index],
		gap.length() if carrying else -1.0, controls._regions.lift.position.x)
	if not is_instance_valid(_bay_edges):
		var paint := Kit.Builder.new()
		var half := shift.bay_half()
		for side: float in [-1.0, 1.0]:
			var edge := Vector3(side * (half.x + 0.09), 0.02, 0)
			paint.box(edge, Vector3(0.15, 0.012, half.y * 2.0), BAY_PAINT)
		_bay_edges = paint.build(_markers, "BayEdges", false, true)
	_bay_edges.global_position = bay
	_bay_edges.show()
	if _opening_delivery:
		return
	if objective.begins_with("Lower the load") or objective.begins_with("Raise the load"):
		controls.highlight = "lift"
	elif objective.begins_with("Unlock"):
		controls.highlight = "locks"
	elif objective.begins_with("Deliver to Bay") or objective.begins_with("Set down at") or objective.begins_with("Back out"):
		controls.highlight = "drive"
	elif not carrying and load.cargo_kind != "container" and elapsed > 0.05:
		controls.highlight = "lift" if _intro_steps._forks_in(truck, mast, load, -truck.global_basis.z) else "drive"


func _update_hud() -> void:
	var status := JobHUD.Status.DISPATCH
	if phase == Phase.RUNNING:
		status = JobHUD.Status.PAUSE if get_tree().paused else JobHUD.Status.ACTIVE
	elif phase != Phase.READY:
		status = JobHUD.Status.RESULTS
	controls.set_race_hud_visible(status == JobHUD.Status.ACTIVE and _dock_stamp < 0)
	var fork_camera := truck.get_node_or_null(NodePath(ForkCamera.NODE))
	if fork_camera != null:
		fork_camera.set_shown(status == JobHUD.Status.ACTIVE)
	hud.show_dock_stamp(status == JobHUD.Status.ACTIVE and _can_stamp())
	if shift != null:
		var shift_objective := shift.objective(truck, elapsed) if phase == Phase.RUNNING else _contract.name as String
		var check_in := _check_in_prompt() if phase == Phase.RUNNING and shift.next_stamp() >= 0 else ""
		if not check_in.is_empty():
			shift_objective = check_in
		if _delivery_helpers:
			_update_delivery_helpers(status, shift_objective)
		if _opening_delivery and status == JobHUD.Status.ACTIVE:
			var first := shift.loads[0]
			if first.tine_contact and first.position.y > 0.07:
				_first_lift = true
			var bay: Vector3 = shift.contract.drops[0]
			var gap := (first.position - bay) * Vector3(1, 0, 1)
			# A low carry can dip below the pickup threshold while still on the forks.
			if _first_lift and shift_objective.begins_with("Pick up") and first.tine_contact and mast.height > 0.15:
				shift_objective = "Deliver to Bay " + shift.contract.numbers[0]
			if not _first_lift:
				var inserted := elapsed > 0.05 and _intro_steps._forks_in(truck, mast, first, -truck.global_basis.z)
				controls.highlight = "lift" if inserted else "drive"
				shift_objective = "Lift the pallet" if inserted else "Drive into the pallet"
			elif shift_objective.begins_with("Deliver to Bay"):
				controls.highlight = "drive"
				if gap.z > 1.1 and absf(gap.x) < 0.6:
					shift_objective = "Bay %s · Follow the arrows" % shift.contract.numbers[0]
			elif shift_objective.begins_with("Lower the load"):
				controls.highlight = "lift"
			else:
				controls.highlight = ""
		if _orientation != null and phase == Phase.RUNNING:
			shift_objective = "Orientation"
		if _crossing_wait and phase == Phase.RUNNING:
			shift_objective = "Pedestrian crossing · Wait"
		if holt != null and phase == Phase.RUNNING and _orientation == null:
			shift_objective += "   ·   Holt %d/%d" % [holt.delivered, holt.plan.size()]
		if _is_paid_yard() and phase == Phase.RUNNING \
				and yard.crossing.contract_warning_at(truck.position, truck.linear_velocity):
			shift_objective = "Cross traffic · Wait"
		hud.show_shift(maxf(0.0, shift.contract.deadline - elapsed), shift_objective, shift.delivered,
			shift.load_count(), status, camera_rig.in_cab, shift.invoice, shift.contract, shift.earned(),
			shift.incident, shift.missing_freight)
		if not order.is_empty():
			hud.show_story(order, status)
			if order.has("challenge"):
				hud._clock.text = "%s  ·  %.1f s" % [order.challenge, elapsed]
			if not _save_notice.is_empty():
				hud._clock.text = _save_notice
		if _orientation != null:
			hud.show_orientation(_orientation.prompt(mast) if phase == Phase.RUNNING else "",
				_orientation.step, OrientationSteps.STEPS.size())
		hud.show_notice(shift.notice() if status == JobHUD.Status.ACTIVE else {})
		hud.show_rush(shift.rush_pending() and status == JobHUD.Status.ACTIVE, shift.rush_rate())
		if _orientation != null and status != JobHUD.Status.DISPATCH:
			if status == JobHUD.Status.RESULTS:
				hud.show_orientation_result(career.cash(), _save_notice)
			return
		if career != null:
			hud.show_career(career, _contract, status, _save_notice, _settlement_saved)
		return
	var job := jobs[job_index]
	var best := best_time(job.id, truck.profile_index)
	var rival_time := rival.finish_time if _is_yard() else 0.0
	_reported_rival_time = rival_time
	var objective: String
	var action := "Restart"
	match phase:
		Phase.READY:
			objective = job.name + "  ·  Bay " + job.number
			if _has_load(job):
				objective += "  ·  %d kg" % roundi(pallet.mass)
			if job.has("goal"):
				objective = job.goal
			action = "Start"
		Phase.RUNNING:
			if job.get("reverse_only", false):
				objective = "Reverse into bay " + job.number + " and stop"
			elif _is_yard() and yard.crossing.warning_at(truck.position):
				objective = "Cross traffic  ·  Wait"
			elif _crossing_wait:
				objective = "Staff on the crossing  ·  Wait"
			elif collected and pallet.cargo_kind == "container":
				objective = "Stack on " + job.number
			elif collected:
				objective = "Deliver to Bay " + job.number
			elif pallet.cargo_kind == "container":
				objective = "Lock on the container"
			elif job_index == JobHUD.FORK_FIT:
				objective = _fork_fit_adjustment()
				if objective.is_empty():
					objective = "Pick up pallet"
			elif (job.pickup as Vector3).y > 0.0:
				objective = "Shelf pickup  ·  %.2f m" % (job.pickup as Vector3).y
			else:
				objective = "Pick up pallet"
		Phase.FINISHED:
			objective = "New best" if _new_best else "Delivered"
			if job.get("lesson", false):
				objective = "Practice complete"
			if _is_yard():
				objective = "Rival wins" if rival_time > 0.0 and rival_time < run_time() else "You win"
				if _new_best:
					objective += "  ·  New best"
			if penalty > 0.0:
				objective += "  ·  +%d s crossing" % roundi(penalty)
			action = "Try again" if job.get("lesson", false) else "Race again"
		Phase.RECOVERY:
			objective = _recovery_message
	var step: Array = _lesson_prompt(job) if phase == Phase.RUNNING and not _crossing_wait else []
	if not step.is_empty():
		objective = step[0]
	controls.highlight = step[1] if not step.is_empty() and status == JobHUD.Status.ACTIVE else ""
	hud.show_notice({})
	hud.show_job(job_index, run_time(), best, objective, action, Truck.PROFILES[truck.profile_index],
		rival_time, status, camera_rig.in_cab)
	# Each course shows its best medal from any truck, each truck its medal on this course.
	var course_medals := {}
	for index: int in JobHUD.TRIAL_INDICES:
		var best_any := MedalArt.NONE
		for profile: int in MEDAL_TIMES[jobs[index].id]:
			best_any = maxi(best_any, best_medal(jobs[index].id, profile))
		course_medals[index] = best_any
	var truck_medals := {}
	if is_trial():
		for profile: int in trucks_for(job):
			truck_medals[profile] = best_medal(job.id, profile)
	var targets := medal_targets(job.id, truck.profile_index)
	hud.show_medals(targets, _run_medal if phase == Phase.FINISHED else -1, course_medals,
		_medal_tally(), medal_slots(), truck_medals, truck.profile_index)


## A lesson prompt with its key added on desktops, like "Accept (Y)".
func _with_key(text: String, key: String) -> String:
	var keys := OS.get_name() != "Android" and not DisplayServer.is_touchscreen_available()
	return text + " (%s)" % key if keys else text


## The step prompt for a lesson that teaches a mechanic, and the control to highlight for it,
## or an empty array to keep the usual objective.
func _lesson_prompt(job: Dictionary) -> Array:
	var pickup: Vector3 = job.pickup
	match job.get("teach", ""):
		"drive_lock":
			if _lesson_step == 0:
				return [_with_key("Drive, then slide off the side of the stick", "H"), "drive"]
			if _lesson_step == 1:
				return [_with_key("Speed locked. Tap Brake to let go", "Space"), "brake"]
			if not _parked_in(job.bay):
				return ["Park in Bay " + job.number, "drive"]
			if not controls.parking_brake:
				return [_with_key("Slide from Brake to the right to park", "P"), "brake"]
			return ["Parked", ""]
		"reach":
			var tips: PackedVector3Array = mast.tine_tips()
			var tip: Vector3 = tips[0] if not tips.is_empty() else truck.global_position
			var near_rack := truck.global_position.z < pickup.z + 2.85
			if not collected:
				if tip.y < pickup.y + 0.04:
					return ["Lift the forks to %.2f m" % (pickup.y + 0.07), "lift"]
				if tip.y > pickup.y + 0.17 and tip.z > pickup.z:
					return ["Lower the forks to %.2f m" % (pickup.y + 0.07), "lift"]
				if tip.z > pickup.z + 0.9:
					return ["Drive up to the rack and stop", "drive"]
				if tip.z > pickup.z + 0.1:
					return ["Push the fork pad up to slide the mast out", "attachment"]
				return ["Lift the pallet off the shelf", "lift"]
			if near_rack and mast.reach_extension > 0.05:
				return ["Pull the fork pad down to bring the mast back", "attachment"]
			if near_rack:
				return ["Back out of the rack", "drive"]
			if pallet.position.y > 0.6:
				return ["Lower the load as you go", "lift"]
		"stamp":
			if _lesson_stamped:
				return ["Manifest stamped", ""]
			if not _stamp_pending():
				return []
			var prompt := _check_in_prompt()
			match prompt:
				"":
					return ["Back into Check-in", "drive"]
				"Lower the forks":
					return [prompt, "lift"]
				"Set parking brake":
					return [_with_key("Slide from Brake to the right to park", "P"), "brake"]
				"Manifest ready":
					return ["Tap Stamp manifest", ""]
			return [prompt, "drive" if prompt == "Back into Check-in" else ""]
		"locks":
			var spreader = mast.spreader
			if spreader == null:
				return []
			var locked: bool = spreader.load_body != null
			if not locked and not collected:
				var top := pallet.global_position.y + Pallet.CONTAINER_SIZE.y
				if spreader.global_position.y < top - 0.12:
					return ["Lift the spreader to the container top", "lift"]
				if spreader.global_position.y > top + 0.12:
					return ["Lower the spreader to the container top", "lift"]
				if spreader.candidate == null:
					return ["Line up over the container and stop", "drive"]
				return ["Tap Locks", "locks"]
			if locked and not collected:
				return ["Lift it clear", "lift"]
			if locked:
				var offset := pallet.global_position - (job.bay as Vector3)
				if absf(offset.x) < 0.4 and absf(offset.z) < 0.4:
					if offset.y > 0.05:
						return ["Lower it onto " + job.number, "lift"]
					return ["Tap Locks to let go", "locks"]
	return []


func _build_markers(job: Dictionary) -> void:
	if _markers != null:
		_markers.get_parent().remove_child(_markers)
		_markers.queue_free()
	_contract_props = null
	_markers = Node3D.new()
	_markers.name = "JobMarkers"
	_bay_edges = null
	_active_layout().add_child(_markers)
	if _is_shop() or _is_timber_yard() or work_venue != null:
		_markers.position.x = -_active_layout().position.x
	if shift != null:
		_build_contract_markers()
		return
	var pickup: Vector3 = job.pickup
	var bay: Vector3 = job.bay
	var route: Array = job.route
	var pickup_floor := Vector3(pickup.x, 0.0, pickup.z)
	var paint := Kit.Builder.new()
	var has_load := _has_load(job)
	if has_load:
		var toward := ((route[0] as Vector3) - pickup_floor) * Vector3(1, 0, 1)
		_pickup_circle(paint, pickup_floor, toward.normalized() if toward.length() > 0.01 else Vector3.BACK,
			job.number)
	var last: Vector3 = route[route.size() - 1]
	var approach := (last - (route[route.size() - 2] as Vector3)).normalized()
	_bay_outline(paint, bay, job.get("bay_half", BAY_HALF), approach, job.number)
	_route(paint, route, bay * Vector3(1, 0, 1), approach)
	if job_index == JobHUD.FORK_FIT:
		for side: float in [-1.0, 1.0]:
			paint.box(Vector3(side * 0.73, 0.012, 1.9), Vector3(0.055, 0.012, 2.8), Kit.IVORY)
	# Dispatch line: an ivory bar with yellow ends.
	var start: Vector3 = job.get("start", START)
	var line_centre := start * Vector3(1, 0, 1) + Vector3(0, 0.02, -1.20)
	if job.has("site"):
		_dress_course(paint, job, line_centre, approach)
	if not job.has("site") or job.get("lesson", false):
		paint.box(line_centre, Vector3(2.6, 0.013, 0.10), Kit.IVORY)
		for side: float in [-1.0, 1.0]:
			paint.box(line_centre + Vector3(side * 1.25, 0.002, 0), Vector3(0.14, 0.013, 0.14), Kit.ENAMEL)
	if job.get("teach", "") == "stamp":
		ReceivingShell.mark_check_in(paint, _markers, Venues.check_in({}), Venues.check_in_desk({}))
	paint.build(_markers, "Paint", false, true)
	if has_load:
		_sign("PICKUP", pickup_floor + Vector3(-0.90, pickup.y + 0.78, -0.50), Kit.INK)
	_sign("BAY " + job.number, bay + Vector3(0, 1.3, -1.30), Kit.INK)
	if pickup.y > 0.0 and job.get("shelf", true):
		var shelf_centre := pickup - Vector3(0, pickup.y * 0.5, 0.02)
		var shelf_size := Vector3(1.16, pickup.y, 0.94)
		warehouse.solid(_markers, "PickupShelf", shelf_centre, shelf_size)
		Pieces.pickup_stand(_markers, shelf_centre, shelf_size)


## Start and finish for a site course: a chequered start line with a cone at each end, and cones
## on the corners of the finish bay at floor level.
func _dress_course(paint: Kit.Builder, job: Dictionary, line_centre: Vector3, approach: Vector3) -> void:
	var square := 0.2
	var race: bool = not job.get("lesson", false)
	for column: int in 13 if race else 0:
		for row: int in 2:
			var at := line_centre + Vector3((column - 6) * square, 0, (row - 0.5) * square)
			paint.box(at, Vector3(square, 0.013, square), Kit.INK if (column + row) % 2 == 0 else Kit.IVORY)
	var cones := Kit.Builder.new()
	for side: float in [-1.0, 1.0] if race else []:
		AisleBlock._cone(cones, line_centre * Vector3(1, 0, 1) + Vector3(side * 1.6, 0, 0))
	var bay: Vector3 = job.bay * Vector3(1, 0, 1)
	var half: Vector2 = job.get("bay_half", BAY_HALF) + Vector2(0.45, 0.45)
	if job.bay.y > 0.0:
		half = Vector2(Pallet.CONTAINER_SIZE.x, Pallet.CONTAINER_SIZE.z) * 0.5 + Vector2(0.45, 0.45)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			# Leave the corners the truck drives through clear of cones.
			if signf(z) == -signf(approach.z) and absf(approach.z) > 0.5:
				continue
			AisleBlock._cone(cones, bay + Vector3(x * half.x, 0, z * half.y))
	cones.build(_markers, "CourseCones")
	var finish := bay - approach * (half.y + 0.25)
	if job.bay.y > 0.0:
		var tag := Kit.label(job.number, 0.5, Kit.IVORY, false, true, false)
		tag.position = job.bay + Vector3(0, -0.5, -approach.z * (Pallet.CONTAINER_SIZE.z * 0.5 + 0.03))
		tag.rotation.y = 0.0 if approach.z < 0.0 else PI
		_markers.add_child(tag)
	for column: int in 9 if race else 0:
		paint.box(finish + Vector3((column - 4) * square, 0.02, 0), Vector3(square, 0.013, square),
			Kit.INK if column % 2 == 0 else Kit.IVORY)


func _build_contract_markers() -> void:
	var paint := Kit.Builder.new()
	var timber_contract := _is_timber_yard()
	var warehouse_contract := not (_is_paid_yard() or timber_contract)
	var trailer: bool = _contract.get("dock_check_in", false)
	var grouped := _contract_id == Contracts.RECEIVING.id
	if grouped:
		ReceivingShell.mark_inbound(paint, _markers, _contract.pickups)
	for index: int in shift.load_count():
		_mark_load(paint, index)
	if shift.misplaced_load() >= 0:
		_mark_misplaced(paint, shift.misplaced_load())
	if warehouse_contract and not _is_shop() and work_venue == null:
		_contract_props = Node3D.new()
		_contract_props.name = "ShiftEquipment"
		_markers.add_child(_contract_props)
		ReceivingShell.stock_contract(_contract_props, _contract.get("family", _contract_id))
		if _contract.has("closure"):
			Props.barrier(_contract_props, _contract.closure)
	if trailer:
		ReceivingShell.mark_check_in(paint, _markers, Venues.check_in(_contract), Venues.check_in_desk(_contract),
			work_venue == null)
	paint.build(_markers, "Paint", false, true)


func _mark_load(paint: Kit.Builder, index: int) -> void:
	var timber_contract := _is_timber_yard()
	var warehouse_contract := not (_is_paid_yard() or timber_contract)
	var on_apron: bool = _contract.get("rough_yard", false)
	var trailer: bool = _contract.get("dock_check_in", false)
	var grouped := _contract_id == Contracts.RECEIVING.id
	var pickup: Vector3 = shift.contract.pickups[index]
	var bay: Vector3 = shift.contract.drops[index]
	var number: String = shift.contract.numbers[index]
	var pickup_floor := pickup * Vector3(1, 0, 1)
	var wide_stock: bool = shift.loads[index].cargo_kind == "container" or shift.loads[index].cargo_kind in Pallet.INDUSTRIAL
	if not warehouse_contract:
		_pickup_circle(paint, pickup_floor, Vector3.BACK, str(index + 1))
	elif not grouped or index >= 3:
		var footprint := shift.loads[index].load_footprint() * 0.5 + Vector2(0.16, 0.14) if wide_stock else Vector2(0.71, 0.59)
		_warehouse_slot(paint, pickup_floor, footprint, Vector3.FORWARD, "")
	if pickup.y > 0.0 and not (_contract.get("high_bay", false) or _contract.get("venue_shelves", false)):
		_contract_stand(pickup)
		var tag := Kit.label(str(index + 1), 0.27, Kit.IVORY, false, false, false)
		tag.position = pickup + Vector3(0, -0.12, 0.49)
		_markers.add_child(tag)
	var approach := Vector3.LEFT if bay.x < -4.0 else Vector3.BACK
	if work_venue != null:
		approach = Vector3.FORWARD if bay.z < 0.0 else Vector3.BACK
	elif trailer:
		approach = Vector3.BACK
	elif timber_contract or (not warehouse_contract and bay.z < 0.0):
		approach = Vector3.FORWARD
	var floor_bay := bay if on_apron else bay * Vector3(1, 0, 1)
	if _opening_delivery:
		_bay_outline(paint, floor_bay, shift.bay_half(), Vector3.FORWARD, number)
		for step: int in range(1, 5):
			var tip := pickup_floor + Vector3(0, 0.022, -step - 0.36)
			paint.arrow(tip, Vector3.FORWARD, 0.5, 0.92, BAY_PAINT)
	elif warehouse_contract:
		_warehouse_slot(paint, floor_bay, shift.bay_half(), approach, number)
	else:
		_bay_outline(paint, floor_bay, shift.bay_half(), approach, number)
		_sign("BAY " + number, bay + approach * 1.45 + Vector3.UP * 1.30, Kit.INK)
	if _contract.get("stack", false):
		var tag := Kit.label(number, 0.31, Kit.IVORY, false, true, false)
		tag.position = bay + Vector3(0, -0.40, 1.27)
		_markers.add_child(tag)
	if bay.y > 0.0 and not on_apron and not wide_stock:
		_contract_stand(bay)


## A sign over the area Dispatch names for a misplaced load, and an orange ring and sign on the
## load itself that stay hidden until the truck finds it.
func _mark_misplaced(_paint: Kit.Builder, index: int) -> void:
	var area := JobBoard.area_centre(shift.event().at)
	_sign("LOAD %d?" % (index + 1), area + Vector3.UP * 3.0, Kit.TIP)
	var markers := _markers
	_markers = Node3D.new()
	_markers.name = "MisplacedFound"
	_markers.visible = shift.misplaced_found
	markers.add_child(_markers)
	var at := shift.start_at(index) * Vector3(1, 0, 1)
	var ring := Kit.Builder.new()
	ring.ring(at + Vector3.UP * 0.022, 1.0, 0.08, Kit.TIP)
	ring.build(_markers, "Paint", false, true)
	_sign("LOAD %d" % (index + 1), at + Vector3.UP * 1.9, Kit.TIP)
	_markers = markers


func _warehouse_slot(paint: Kit.Builder, at: Vector3, half: Vector2, approach: Vector3, number: String) -> void:
	var side := approach.cross(Vector3.UP)
	var depth := absf(approach.dot(Vector3(half.x, 0, half.y)))
	var width := absf(side.dot(Vector3(half.x, 0, half.y)))
	var centre := at + Vector3.UP * 0.017
	for edge: float in [-1.0, 1.0]:
		var offset := side * width * edge
		paint.stripe(centre + offset - approach * depth, centre + offset + approach * depth, 0.043, Kit.IVORY)
	paint.stripe(centre + approach * depth - side * width, centre + approach * depth + side * width,
		0.043, Kit.IVORY)
	if not number.is_empty():
		var tag := Kit.label(number, 0.51, Kit.IVORY, true, true)
		tag.basis = Basis(Vector3.UP, atan2(-approach.x, -approach.z)) * Basis(Vector3.RIGHT, -PI * 0.5)
		tag.position = at - approach * (depth - 0.24) + Vector3.UP * 0.020
		_markers.add_child(tag)


func _contract_stand(at: Vector3) -> void:
	var size := Vector3(1.18, at.y, 0.96)
	var centre := at - Vector3.UP * (at.y * 0.5)
	if _is_shop():
		shop.build_pickup_stand(_markers, centre, size)
		return
	warehouse.solid(_markers, "PalletStand", centre, size)
	if _is_paid_yard():
		Yard.FreightYard.transfer_stand(_markers, centre, size)
	else:
		Pieces.pickup_stand(_markers, centre, size)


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


func restart_story() -> void:
	if order.is_empty() or _ending:
		return
	if company_owner != null and company_owner.save_progress(order.booking_id, {}) != OK:
		_save_notice = "Could not reset saved progress."
		_update_hud()
		return
	_pending_job = job_index
	_pending_start = true
	_set_paused(false)


func _save_progress() -> void:
	if shift.delivered == _saved_count or order.has("event") or order.has("two_crew") \
			or order.has("blockers") or order.has("cover") or order.has("displaced") or shift.missing_freight:
		return
	if truck.linear_velocity.length() > 0.6 or _dock_stamp >= 0 or truck.is_tipped():
		return
	var checkpoint := shift.progress(truck, elapsed)
	if checkpoint.is_empty():
		return
	if company_owner.save_progress(order.booking_id, checkpoint) == OK:
		_saved_count = shift.delivered
	else:
		_saved_count = shift.delivered
		shift.hint("Could not save this stop.")


func _save_story() -> bool:
	if company_owner == null or _settlement_saved:
		return true
	_settlement_saved = company_owner.finish_story(order.booking_id, shift.invoice) == OK
	if not _settlement_saved:
		_save_notice = "Could not save. Tap Dispatch to retry."
		hud.show()
		_update_hud()
	return _settlement_saved


func _tow() -> void:
	if worksite == null or not get_tree().paused:
		return
	_set_paused(false)
	if not worksite.recover():
		shift.hint("Start area blocked. Move the freight or restart.")


func _practise_order(lesson: String) -> void:
	var index := JobHUD.LESSON_LABELS.find(lesson)
	if index < 0 or not get_tree().paused:
		return
	get_tree().paused = false
	practice_requested.emit(JobHUD.LESSON_INDICES[index])


func _exit_story() -> void:
	if _ending and not _save_story():
		return
	get_tree().paused = false
	main_menu_requested.emit()
