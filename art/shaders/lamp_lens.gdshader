// Truck lamp lens that glows toward the front of the truck (model -Z) and down only. Faces
// turned back, up or to the side show the dark lamp housing, so guard lamps don't glow from
// behind or above.
shader_type spatial;
render_mode cull_back;

uniform vec3 glass : source_color = vec3(0.96, 0.94, 0.88);
uniform vec3 housing : source_color = vec3(0.07, 0.07, 0.075);
uniform vec3 light : source_color = vec3(0.77, 0.75, 0.70);
// 1.0 by day; Truck lights raise it at night.
uniform float glow = 1.0;

varying float facing;

void vertex() {
	facing = max(smoothstep(0.3, 0.7, -NORMAL.z), smoothstep(0.5, 0.8, -NORMAL.y));
}

void fragment() {
	ALBEDO = mix(housing, glass, facing);
	ROUGHNESS = 0.3;
	EMISSION = light * glow * facing;
}
