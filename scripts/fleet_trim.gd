extends RefCounted

const Paint := preload("res://art/kit/truck_paint.gd")
const Kit := preload("res://art/kit/service_kit.gd")
static var _finish: Shader


static func apply(truck: Node, profile: int, kit: Dictionary) -> void:
	var old := truck.get_node_or_null(^"FleetBeacon")
	if old != null:
		old.free()
	if kit.get("beacon", false):
		_beacon(truck)
	var art: Node3D = truck.get_node("TruckArt")
	Paint.apply(art, profile, kit.get("paint", 0))
	var stripes: bool = kit.get("stripes", false)
	var dirt := 1.0 - clampf(kit.get("condition", 100) / 100.0, 0.0, 1.0)
	if kit.get("clean", false):
		dirt = 0.0
	if not stripes and dirt == 0.0:
		return
	var livery: String = Paint.PALETTES[profile][0]
	for node: Node in art.find_children("*", "MeshInstance3D", true, false):
		var piece := node as MeshInstance3D
		if piece.mesh == null or not _visible_part(piece, art):
			continue
		for surface: int in piece.mesh.get_surface_count():
			var original := piece.mesh.surface_get_material(surface)
			if original == null or original.resource_name != livery:
				continue
			var coat := piece.get_active_material(surface) as BaseMaterial3D
			if coat == null:
				continue
			var finish := ShaderMaterial.new()
			finish.shader = _shader()
			finish.set_shader_parameter("paint", coat.albedo_color)
			finish.set_shader_parameter("worn", sqrt(dirt))
			finish.set_shader_parameter("stripes", stripes)
			# Anchor the markings to the truck so turning and tilting leave them in place.
			finish.set_shader_parameter("body", art.get_parent().global_transform.affine_inverse() * piece.global_transform)
			piece.set_surface_override_material(surface, finish)


static func _visible_part(piece: Node3D, art: Node3D) -> bool:
	var node: Node = piece
	while node != art:
		if node is Node3D and (not node.visible or node.name == &"Operator"):
			return false
		node = node.get_parent()
	return true


static func _shader() -> Shader:
	if _finish == null:
		_finish = Shader.new()
		_finish.code = """
shader_type spatial;
uniform vec4 paint : source_color;
uniform float worn;
uniform bool stripes;
uniform mat4 body;
varying vec3 position_on_truck;

void vertex() {
	position_on_truck = (body * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 p = position_on_truck;
	vec3 coat = paint.rgb;
	float band = p.y - 0.10 + 0.08 * abs(p.x);
	if (stripes && abs(band) < 0.098) {
		coat = abs(band - 0.026) < 0.041 ? vec3(0.86, 0.79, 0.58) : vec3(0.012, 0.039, 0.084);
	}
	float fleck = fract(sin(dot(floor(p * 45.0), vec3(12.98, 78.23, 37.71))) * 4375.85);
	float mud = worn * (1.0 - smoothstep(-0.32, 0.36, p.y + 0.12 * sin(23.0 * (p.z + p.x)) + 0.28 * fleck));
	ALBEDO = mix(coat, vec3(0.12, 0.072, 0.032), mud);
	ROUGHNESS = mix(0.42, 0.95, mud);
}
"""
	return _finish


static func _beacon(truck: Node) -> void:
	var guard: CollisionShape3D = truck.get_node("OverheadGuard")
	var extent: Vector3 = guard.shape.size
	var bar := Node3D.new()
	bar.name = "FleetBeacon"
	# Keep the left corner free for the night beacon.
	bar.position = guard.position + Vector3(extent.x * 0.23, extent.y * 0.5, extent.z * 0.5 - 0.12)
	truck.add_child(bar)
	var base := Kit.Builder.new()
	base.box(Vector3(0, 0.028, 0), Vector3(0.32, 0.06, 0.14), Kit.INK_DEEP, 0.01)
	base.build(bar, "Socket")
	var lens := StandardMaterial3D.new()
	lens.albedo_color = Kit.TIP
	lens.emission_enabled = true
	lens.emission = Color("ff9b0a")
	lens.emission_energy_multiplier = 1.7
	for side: int in [-1, 1]:
		var light := MeshInstance3D.new()
		light.mesh = Kit.bevel_box_mesh(Vector3(0.135, 0.088, 0.125), 0.012)
		light.material_override = lens
		light.position = Vector3(side * 0.075, 0.10, 0)
		bar.add_child(light)
