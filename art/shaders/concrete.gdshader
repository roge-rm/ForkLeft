// Warm grey polished concrete for the Floor Plan Wayfinding kit, in world space metres.
// Soft mottling, faint trowel arcs, a slight tone shift per slab and thin expansion joints.
// Detail fades out where it would shimmer in the distance.
shader_type spatial;
render_mode cull_back;

uniform vec3 albedo : source_color = vec3(0.66, 0.635, 0.604);
uniform vec3 joint_colour : source_color = vec3(0.52, 0.5, 0.47);
uniform float joint_size = 4.0;
uniform float joint_width = 0.012;
uniform float mottle = 0.05;
uniform float trowel = 0.03;
uniform float roughness = 0.8;
// 0 dry, 1 rained on: darker, with glossy patches where water lies.
uniform float wetness = 0.0;

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 blur = fwidth(p);
	float fade = 1.0 - smoothstep(0.03, 0.10, max(blur.x, blur.y));
	vec3 colour = albedo;
	// Large soft mottling and a small tone change per slab.
	float m = noise(p * 0.35) * 0.6 + noise(p * 1.3) * 0.4;
	colour *= 1.0 + (m - 0.5) * mottle * 2.0;
	colour *= 1.0 + (hash(floor(p / joint_size) + 7.0) - 0.5) * 0.04;
	// Trowel arcs around a jittered centre per 1.6 m cell.
	vec2 cell = floor(p / 1.6);
	vec2 centre = (cell + 0.5 + (vec2(hash(cell), hash(cell + 3.1)) - 0.5) * 0.8) * 1.6;
	float arc = sin(length(p - centre) * 11.0) * 0.5 + 0.5;
	colour *= 1.0 - arc * trowel * fade * noise(p * 2.0);
	// Expansion joints.
	vec2 dist = abs(fract(p / joint_size - 0.5) - 0.5) * joint_size;
	vec2 lines = 1.0 - smoothstep(vec2(joint_width) - blur, vec2(joint_width) + blur, dist);
	colour = mix(colour, joint_colour, max(lines.x, lines.y) * mix(0.35, 1.0, fade));
	float sheen = wetness * smoothstep(0.28, 0.62, noise(p * 0.45) * 0.7 + noise(p * 1.9) * 0.3);
	ALBEDO = colour * (1.0 - 0.34 * wetness - 0.08 * sheen);
	ROUGHNESS = mix(roughness, 0.16, max(sheen, wetness * 0.35));
	SPECULAR = mix(0.12, 0.5, max(sheen, wetness * 0.4));
}
