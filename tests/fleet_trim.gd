extends SceneTree

const Depot := preload("res://scripts/depot_view.gd")
const Trim := preload("res://scripts/fleet_trim.gd")
const Truck := preload("res://scripts/truck.gd")

var _failures := 0


class Fleet extends RefCounted:
	func truck_kit(_profile: int) -> Dictionary:
		return {"condition": 45, "paint": 1, "stripes": true, "beacon": true}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var view := Depot.new()
	root.add_child(view)
	view.size = Vector2(440, 300)
	view.rotate_preview = false
	var fleet := Fleet.new()
	for profile: int in Truck.PROFILES.size():
		view.setup(fleet, profile)
		await process_frame
		var truck := view._truck
		var coating := _finish(truck)
		_expect(coating != null and coating.get_shader_parameter("stripes")
			and coating.get_shader_parameter("worn") > 0, "Stripes and dirt", profile)
		_expect(truck.has_node("FleetBeacon"), "Roof light", profile)
		view.set_paint(2)
		_expect(_finish(truck) != null, "Repainting keeps the trim", profile)
		var outside := view._camera.global_transform
		view.set_cab(true)
		_expect(view._camera.projection == Camera3D.PROJECTION_PERSPECTIVE
			and view._camera.global_position.distance_to(truck.global_position) < 3.0, "Cab", profile)
		view.set_cab(false)
		_expect(view._camera.global_transform.is_equal_approx(outside)
			and view._camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "Return to exterior", profile)
		var kit := fleet.truck_kit(profile)
		kit.clean = true
		Trim.apply(truck, profile, kit)
		coating = _finish(truck)
		_expect(coating != null and coating.get_shader_parameter("worn") == 0, "Wash", profile)
		Trim.apply(truck, profile, {})
		_expect(_finish(truck) == null and not truck.has_node("FleetBeacon"), "Rental reset", profile)
	view.queue_free()
	await process_frame
	print("Fleet trim failures: ", _failures)
	quit(mini(1, _failures))


func _finish(truck: Truck) -> ShaderMaterial:
	for piece: MeshInstance3D in truck.get_node("TruckArt").find_children("*", "MeshInstance3D", true, false):
		for i: int in piece.get_surface_override_material_count():
			var material := piece.get_surface_override_material(i) as ShaderMaterial
			if material != null and material.shader == Trim._finish:
				return material
	return null


func _expect(ok: bool, check: String, profile: int) -> void:
	if not ok:
		printerr(check, " failed on ", Truck.PROFILES[profile].name)
		_failures += 1
