// A rain puddle: a dark, glossy, ragged patch that picks up the sky, with small ripple rings.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform float seed = 0.0;
uniform float night = 0.0;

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

void fragment() {
	vec2 centred = UV * 2.0 - 1.0;
	float ragged = noise(UV * 3.1 + seed) * 0.6 + noise(UV * 7.3 + seed * 1.7) * 0.4;
	float shape = length(centred) + (ragged - 0.5) * 0.7;
	float body = 1.0 - smoothstep(0.42, 0.78, shape);
	// Ripple rings: one drop per cell at a time, spreading and fading.
	vec2 cells = UV * vec2(7.0, 5.0);
	vec2 cell = floor(cells);
	float ring = 0.0;
	for (int dx = -1; dx <= 1; dx++) {
		for (int dz = -1; dz <= 1; dz++) {
			vec2 c = cell + vec2(float(dx), float(dz));
			float phase = fract(TIME * 0.8 + hash(c + seed));
			vec2 centre = c + 0.5 + (vec2(hash(c * 1.3 + seed), hash(c * 2.1 - seed)) - 0.5) * 0.6;
			float d = length(cells - centre);
			ring += (1.0 - phase) * (1.0 - smoothstep(0.0, 0.07, abs(d - phase * 0.7)));
		}
	}
	ring *= body;
	// Grazing views see the sky in the water; looking down sees the dark bottom.
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 bottom = mix(vec3(0.13, 0.14, 0.15), vec3(0.03, 0.04, 0.06), night);
	vec3 sky = mix(vec3(0.80, 0.83, 0.87), vec3(0.10, 0.13, 0.19), night);
	// A darker wet margin, then open water.
	float open = smoothstep(0.25, 0.85, body);
	ALBEDO = mix(bottom, sky, fresnel * open) + ring * mix(0.12, 0.05, night);
	ROUGHNESS = 0.04 + ring * 0.25;
	SPECULAR = 0.65;
	METALLIC = 0.0;
	ALPHA = body * 0.88;
}
