extends SceneTree

const Handling := preload("res://scripts/handling.gd")
const CameraRig := preload("res://scripts/camera_rig.gd")

var saves := 0
var failed := false


func _initialize() -> void:
	var options := ConfigFile.new()
	var form := VBoxContainer.new()
	Handling.add_settings(form, options, func() -> void: saves += 1)
	var preset: OptionButton = form.get_child(0).get_child(1)
	_check(not Handling.read(options).assisted, "Standard starts without assistance")
	preset.item_selected.emit(1)
	_check(Handling.read(options).guides and Handling.read(options).target_scale > 1.0, "Relaxed")
	form.get_child(1).get_child(1).item_selected.emit(0)
	form.get_child(4).get_child(1).item_selected.emit(2)
	var config := ConfigFile.new()
	_check(config.parse(options.encode_to_text()) == OK, "Round trip")
	var values := Handling.read(config)
	_check(not values.guides and values.soft_drive and values.vibration == 2, "Custom settings")
	preset.item_selected.emit(2)
	var sim := Handling.read(options)
	_check(sim.clearance > 0 and sim.damage_scale < 1.0 and not sim.assisted, "Simulation")
	_check(sim.vibration == 2 and saves == 4, "Preserve haptic preference")
	form.free()
	for axis: float in [0.0, 0.1, 0.3, 0.5, 1.0]:
		var response := Handling.drive_axis(axis, true)
		_check(Handling.drive_axis(axis, false) == axis, "Standard stays linear")
		_check(response == -Handling.drive_axis(-axis, true), "Symmetric drive")
		_check(response < axis if axis > 0 and axis < 0.5 else response == axis, "Soft centre")
	var rig := CameraRig.new()
	var truck := RigidBody3D.new()
	rig.truck = truck
	rig.controls = {"lift": 1, "tilt": 0, "fork_shift": 0, "fork_spread": 0, "reach": 0}
	rig._snap_origin = Vector2.ZERO
	rig.yaw = 1.0
	rig._schedule_snap_back()
	rig._update_snap(3)
	_check(rig.yaw == 1.0, "Preserve view during placement")
	rig.controls.lift = 0
	truck.linear_velocity = Vector3.FORWARD
	rig._update_snap(2.18)
	_check(is_equal_approx(rig.yaw, 0.5), "Ease on departure")
	rig._cancel_snap_back()
	rig._update_snap(3)
	_check(is_equal_approx(rig.yaw, 0.5), "Cancel during return")
	rig.free()
	truck.free()
	if not failed:
		print("Handling preferences, input curve and camera return passed.")
	quit(int(failed))


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		failed = true
