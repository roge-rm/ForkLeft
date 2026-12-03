extends Node3D
## Fork laser upgrade: a thin red line on whatever is ahead of the fork tips, at fork height.
## A ray from between the tips finds the surface; a short unshaded quad lies on it. No light.

const NODE := &"ForkLaser"
const RANGE := 9.0
const RED := Color("ff2a1f")
# The line fans out from the tips: this half angle, within these widths in metres.
const FAN := 9.0
const WIDTH := Vector2(0.16, 1.1)
const THICKNESS := 0.018
# A soft red band around the line so it reads from the cab.
const GLOW := 0.06
# Loads on the forks are skipped so the line lands past them.
const MAX_SKIPS := 3

var line: MeshInstance3D
var _truck: RigidBody3D
var _query := PhysicsRayQueryParameters3D.new()


## The truck's laser, made on first use.
static func of(truck: RigidBody3D) -> Node3D:
	var found := truck.get_node_or_null(NodePath(NODE)) as Node3D
	if found == null:
		found = new()
		found.name = NODE
		truck.add_child(found)
	return found


func _ready() -> void:
	_truck = get_parent() as RigidBody3D
	var quad := QuadMesh.new()
	quad.size = Vector2(1, THICKNESS)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = RED
	paint.disable_receive_shadows = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	line = MeshInstance3D.new()
	line.name = "Line"
	line.mesh = quad
	line.material_override = paint
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.top_level = true
	line.hide()
	add_child(line)
	var band := QuadMesh.new()
	band.size = Vector2(1.06, GLOW)
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.5, Color(1, 1, 1, 1))
	var soft := GradientTexture2D.new()
	soft.gradient = fade
	soft.fill_from = Vector2(0, 0)
	soft.fill_to = Vector2(0, 1)
	soft.width = 4
	soft.height = 32
	var haze := StandardMaterial3D.new()
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	haze.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	haze.albedo_color = Color(RED.r, RED.g * 0.6, RED.b * 0.6, 0.55)
	haze.albedo_texture = soft
	haze.cull_mode = BaseMaterial3D.CULL_DISABLED
	var glow := MeshInstance3D.new()
	glow.name = "Glow"
	glow.mesh = band
	glow.material_override = haze
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.position.z = -0.001
	# Under the line, so it scales with the line's width.
	line.add_child(glow)


func _physics_process(_delta: float) -> void:
	aim()


## Places the line on the first surface ahead of the forks. Returns the hit, or {} for none.
func aim() -> Dictionary:
	var mast = _truck.get_node_or_null(^"MastMount")
	if not is_inside_tree() or mast == null or mast.tine_tips().is_empty():
		line.hide()
		return {}
	var tips: Transform3D = mast.fork_tip_frame()
	var ahead := -tips.basis.z
	var from := tips.origin + ahead * 0.01
	_query.from = from
	_query.to = from + ahead * RANGE
	var skip: Array[RID] = [_truck.get_rid()]
	var hit := {}
	for attempt: int in MAX_SKIPS + 1:
		_query.exclude = skip
		hit = _truck.get_world_3d().direct_space_state.intersect_ray(_query)
		var body := hit.get("collider") as Object
		if body == null or body.get(&"tine_truck") != _truck:
			break
		skip.append(hit.rid)
		hit = {}
	if hit.is_empty():
		line.hide()
		return {}
	var normal: Vector3 = hit.normal
	var across := tips.basis.x.slide(normal)
	if across.length() < 0.1:
		across = normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.FORWARD)
	across = across.normalized()
	var up := normal.cross(across).normalized()
	var distance := from.distance_to(hit.position)
	var width := clampf(2.0 * distance * tan(deg_to_rad(FAN)), WIDTH.x, WIDTH.y)
	line.global_transform = Transform3D(Basis(across * width, up, normal), hit.position + normal * 0.006)
	line.show()
	return hit
