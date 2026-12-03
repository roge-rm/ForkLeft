shader_type spatial;
render_mode cull_back;

uniform vec3 gravel_colour : source_color = vec3(0.58, 0.49, 0.37);
uniform vec3 mud_region;
uniform vec3 mud_colour : source_color = vec3(0.37, 0.29, 0.23);
// 0 dry, 1 rained on: darker gravel with glossy wet patches.
uniform float wetness = 0.0;

varying vec2 ground;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 u = fract(p);
	u = u * u * (3.0 - 2.0 * u);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x),
		mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), u.x), u.y);
}

void vertex() {
	ground = VERTEX.xz;
}

void fragment() {
	float wide = noise(ground * 0.8);
	vec2 blur = fwidth(ground);
	float detail = 1.0 - smoothstep(0.016, 0.09, max(blur.x, blur.y));
	float edge = min(min(ground.x - mud_region.x, mud_region.y - ground.x), mud_region.z - abs(ground.y));
	float muddy = smoothstep(-0.29, 0.35, edge + (noise(ground * 2.7) - 0.5) * 0.38);
	float fine = mix(noise(ground * 31.0), noise(ground * 12.0), muddy);
	float damp = smoothstep(0.33, 0.65, noise(ground * vec2(2.5, 0.75)));
	float rut = 1.0 - smoothstep(0.08, 0.36, min(abs(ground.x - 3.5), abs(ground.x - 5.0)));
	float patches = muddy * damp * rut;
	ALBEDO = mix(gravel_colour, mud_colour, muddy) * (0.84 + 0.25 * wide + detail * 0.26 * fine - 0.19 * patches);
	float sheen = wetness * max(smoothstep(0.45, 0.7, wide), muddy * 0.8);
	ALBEDO *= 1.0 - 0.3 * wetness;
	ROUGHNESS = mix(mix(mix(0.96, 0.86, muddy), 0.39, patches), 0.22, sheen);
	SPECULAR = mix(0.18, 0.45, sheen);
}
