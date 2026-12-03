// Soft lit material for the Floor Plan Wayfinding kit.
// Standard lighting with a gentle height gradient that darkens parts near the floor,
// standing in for ambient occlusion on the compatibility renderer.
shader_type spatial;
render_mode cull_back;

uniform vec3 albedo : source_color = vec3(0.94, 0.91, 0.84);
uniform float roughness = 0.62;
uniform float specular_amount = 0.22;
// Brightness at floor level, rising to full at shade_height metres.
uniform float base_shade = 0.8;
uniform float shade_height = 1.2;
// 0 dry, 1 rained on. Only floor paint sets it.
uniform float wetness = 0.0;

varying float height;

void vertex() {
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float lift = smoothstep(0.0, shade_height, height);
	ALBEDO = albedo * mix(base_shade, 1.0, lift) * (1.0 - 0.22 * wetness);
	ROUGHNESS = mix(roughness, 0.2, wetness);
	SPECULAR = mix(specular_amount, 0.5, wetness);
	METALLIC = 0.0;
}
