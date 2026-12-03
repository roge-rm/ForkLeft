// Steel road plate: grey with a raised diamond tread. Wet, it darkens with water lying between
// the tread.
shader_type spatial;
render_mode cull_back;

uniform vec2 size = vec2(2.4, 1.5);
// 0 dry, 1 rained on.
uniform float wetness = 1.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec2 p = local_pos.xz * 8.0;
	vec2 cell = floor(p);
	vec2 f = fract(p) - 0.5;
	float flip = mod(cell.x + cell.y, 2.0) * 2.0 - 1.0;
	vec2 r = vec2(f.x + flip * f.y, f.y - flip * f.x) * 0.7071;
	vec2 blur = fwidth(p);
	float fade = 1.0 - smoothstep(0.15, 0.5, max(blur.x, blur.y));
	float tread = (1.0 - smoothstep(0.26, 0.34, length(vec2(r.x * 3.2, r.y)))) * fade;
	vec2 margin = size * 0.5 - abs(local_pos.xz);
	float edge = smoothstep(0.0, 0.035, min(margin.x, margin.y));
	vec3 steel = mix(vec3(0.42, 0.42, 0.41), vec3(0.30, 0.31, 0.32), wetness);
	// Dry steel picks up rust-brown scuffs where tires run.
	float scuff = smoothstep(0.35, 0.75, fract(sin(dot(floor(local_pos.xz * 3.0), vec2(12.9898, 78.233))) * 43758.5453));
	steel = mix(steel, steel * vec3(1.0, 0.9, 0.8), scuff * 0.35 * (1.0 - wetness));
	ALBEDO = mix(steel * 0.75, steel * (0.9 + tread * 0.4), edge);
	ROUGHNESS = mix(mix(0.12, 0.45, tread), mix(0.55, 0.7, tread), 1.0 - wetness);
	METALLIC = 0.5;
	SPECULAR = 0.5;
}
