// Steel road plate, wet: dark grey with a raised diamond tread and water lying between it.
shader_type spatial;
render_mode cull_back;

uniform vec2 size = vec2(2.4, 1.5);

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
	vec3 steel = vec3(0.30, 0.31, 0.32);
	ALBEDO = mix(steel * 0.75, steel * (0.9 + tread * 0.4), edge);
	ROUGHNESS = mix(0.12, 0.45, tread);
	METALLIC = 0.5;
	SPECULAR = 0.5;
}
