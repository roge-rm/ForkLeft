extends RefCounted

const CLOUDS := preload("res://art/shaders/cloud_sky.gdshader")
const PREVIOUS := &"sky_before_clouds"

static var _skies := {}


static func clear(environment: Environment) -> void:
	if environment.has_meta(PREVIOUS):
		environment.sky = environment.get_meta(PREVIOUS)
		environment.remove_meta(PREVIOUS)


static func apply(environment: Environment, night: bool, rain: bool) -> void:
	var condition := int(night) * 2 + int(rain)
	if not _skies.has(condition):
		var paint := ShaderMaterial.new()
		paint.shader = CLOUDS
		paint.set_shader_parameter("night", night)
		paint.set_shader_parameter("rain", rain)
		var sky := Sky.new()
		sky.radiance_size = Sky.RADIANCE_SIZE_64
		sky.sky_material = paint
		_skies[condition] = sky
	environment.set_meta(PREVIOUS, environment.sky)
	environment.sky = _skies[condition]
