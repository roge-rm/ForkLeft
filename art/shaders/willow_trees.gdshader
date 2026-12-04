shader_type spatial;
// Willow treeline: bark and foliage share one atlas, cut out with alpha scissor.
// The meshes carry crown normals and baked shade in vertex colour, and each MultiMesh
// instance adds a tint through COLOR and a haze amount in INSTANCE_CUSTOM.r.
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 haze_colour : source_color = vec3(0.514, 0.58, 0.53);

varying float haze;

void vertex() {
	haze = INSTANCE_CUSTOM.r;
}

void fragment() {
	vec4 texel = texture(atlas, UV);
	// Smaller mip levels average the needles into thin alpha, so lift it with distance.
	vec2 texels = UV * vec2(textureSize(atlas, 0));
	float footprint = max(dot(dFdx(texels), dFdx(texels)), dot(dFdy(texels), dFdy(texels)));
	ALPHA = texel.a * (1.0 + max(0.0, 0.5 * log2(footprint)) * 0.35);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = mix(texel.rgb * COLOR.rgb, haze_colour, haze);
	ROUGHNESS = 0.9;
	// Back faces keep the outward crown normal instead of the flipped one.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
