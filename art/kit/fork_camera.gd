extends Node3D
## Fork camera upgrade: a small picture from the fork tips, shown in cab view. It renders into a
## small SubViewport about 20 times a second with a short draw distance and no light shadows of
## its own, to keep phones fast. The camera follows the forks through lift, tilt and side shift.

const CabRain := preload("res://art/kit/rain.gd")

const NODE := &"ForkCamera"
# Render size in pixels and shown size in HUD units (800 x 450 base), both 16:9.
const RENDER_SIZE := Vector2i(208, 117)
const SHOWN_SIZE := Vector2(176, 99)
const FRAMES_PER_SECOND := 20.0
const FOV := 64.0
const FAR := 14.0
# Just above the fork tops at the tips, tipped down a little to show the floor ahead.
const EYE := Vector3(0, 0.035, -0.03)
const PITCH := -7.0
const BORDER := Color(0.06, 0.105, 0.145, 0.91)
const MARK := Color("E8B923")

var view: SubViewport
var eye: Camera3D
var picture: TextureRect
var _truck: RigidBody3D
var _clock := 0.0


## The truck's fork camera, made on first use.
static func of(truck: RigidBody3D) -> Node3D:
	var found := truck.get_node_or_null(NodePath(NODE)) as Node3D
	if found == null:
		found = new()
		found.name = NODE
		truck.add_child(found)
	return found


func _ready() -> void:
	_truck = get_parent() as RigidBody3D
	view = SubViewport.new()
	view.name = "View"
	view.size = RENDER_SIZE
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.positional_shadow_atlas_size = 0
	view.msaa_3d = Viewport.MSAA_DISABLED
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	view.use_occlusion_culling = false
	view.gui_disable_input = true
	view.audio_listener_enable_3d = false
	add_child(view)
	eye = Camera3D.new()
	eye.fov = FOV
	eye.near = 0.02
	eye.far = FAR
	eye.set_cull_mask_value(CabRain.LAYER, false)
	view.add_child(eye)
	# Drawn before the drive controls and the HUD, which come later in the scene.
	var frame := PanelContainer.new()
	frame.name = "Picture"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = BORDER
	style.set_corner_radius_all(6)
	style.set_content_margin_all(3)
	frame.add_theme_stylebox_override("panel", style)
	add_child(frame)
	picture = TextureRect.new()
	picture.texture = view.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.custom_minimum_size = SHOWN_SIZE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(picture)
	# Two short ticks at fork height: the eye is tipped down by PITCH, so level sits above centre.
	var level := 0.5 - 0.5 * tan(deg_to_rad(-PITCH)) / tan(deg_to_rad(FOV * 0.5))
	for span: Vector2 in [Vector2(0.04, 0.2), Vector2(0.8, 0.96)]:
		var tick := ColorRect.new()
		tick.color = MARK
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tick.anchor_left = span.x
		tick.anchor_right = span.y
		tick.anchor_top = level
		tick.anchor_bottom = level
		tick.offset_top = -1.0
		tick.offset_bottom = 1.0
		picture.add_child(tick)
	set_shown(false)
	_follow()


## Puts the picture with its top left corner at `at`, in HUD units.
func place(at: Vector2, scale_by: float) -> void:
	var frame := get_node(^"Picture") as Control
	picture.custom_minimum_size = SHOWN_SIZE * scale_by
	frame.size = Vector2.ZERO
	frame.position = at


## Shows the picture and keeps it rendering, or hides it and stops rendering.
func set_shown(shown: bool) -> void:
	(get_node(^"Picture") as Control).visible = shown
	set_process(shown)


func _process(delta: float) -> void:
	_clock += delta
	if _clock < 1.0 / FRAMES_PER_SECOND:
		return
	_clock = fmod(_clock, 1.0 / FRAMES_PER_SECOND)
	_follow()
	view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _follow() -> void:
	var mast = _truck.get_node_or_null(^"MastMount")
	if mast == null or mast.tine_tips().is_empty():
		return
	var tips: Transform3D = mast.fork_tip_frame()
	eye.global_transform = tips.translated_local(EYE) * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(PITCH)))
