// Water drops hanging along the top of the view in cab view, under the overhead guard.
// Drawn over the whole screen from a quad on the camera; only the top band has drops.
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;

uniform float night = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
}

void fragment() {
	float aspect = VIEWPORT_SIZE.x / max(VIEWPORT_SIZE.y, 1.0);
	// The quad's UV runs bottom to top here, so the band is measured down from the top edge.
	float down = 1.0 - UV.y;
	float band = 1.0 - smoothstep(0.06, 0.26, down);
	vec2 p = vec2(UV.x * aspect, down) * 13.0;
	float shade = 0.0;
	float light = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		vec2 q = p * (1.0 + float(layer) * 0.7) + vec2(float(layer) * 3.7, 0.0);
		vec2 cell = floor(q);
		float h = hash(cell);
		if (h < 0.5) {
			continue;
		}
		// Each drop creeps down its cell and starts again from the top.
		float life = fract(TIME * (0.04 + 0.07 * hash(cell + 1.7)) + h * 7.0);
		vec2 centre = cell + vec2(0.25 + 0.5 * hash(cell + 3.1), 0.25 + 0.5 * life);
		float r = 0.10 + 0.14 * hash(cell + 5.3);
		vec2 d = (q - centre) * vec2(1.0, 0.85);
		float bead = 1.0 - smoothstep(r * 0.7, r, length(d));
		float rim = bead * smoothstep(r * 0.3, r, length(d));
		float glint = bead * (1.0 - smoothstep(0.0, r * 0.45, length(d + vec2(r * 0.3, r * 0.35))));
		float trail = (1.0 - smoothstep(r * 0.12, r * 0.3, abs(q.x - centre.x)))
			* step(cell.y, q.y) * step(q.y, centre.y) * 0.35;
		shade += rim + trail * 0.6;
		light += glint;
	}
	vec3 bright = mix(vec3(0.92, 0.95, 1.0), vec3(0.55, 0.6, 0.7), night);
	ALBEDO = mix(vec3(0.08, 0.09, 0.1), bright, clamp(light * 2.0, 0.0, 1.0));
	ALPHA = clamp(shade * 0.28 + light * 0.45, 0.0, 0.6) * band;
}
