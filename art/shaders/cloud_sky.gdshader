shader_type sky;

uniform bool night = false;
uniform bool rain = false;

float grain(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float cloud_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 f = fract(point);
	vec2 edge = f * f * (3.0 - 2.0 * f);
	float bottom = mix(grain(cell), grain(cell + vec2(1.0, 0.0)), edge.x);
	float top = mix(grain(cell + vec2(0.0, 1.0)), grain(cell + vec2(1.0, 1.0)), edge.x);
	return mix(bottom, top, edge.y);
}

void sky() {
	float elevation = EYEDIR.y;
	float above = max(0.0, elevation);
	vec3 zenith = night ? vec3(0.031, 0.055, 0.105) : vec3(0.34, 0.56, 0.76);
	vec3 horizon = night ? vec3(0.125, 0.173, 0.235) : vec3(0.77, 0.84, 0.88);
	vec3 ground = night ? vec3(0.053, 0.074, 0.096) : vec3(0.43, 0.46, 0.44);
	if (rain && !night) {
		zenith = vec3(0.39, 0.44, 0.51);
		horizon = vec3(0.65, 0.69, 0.73);
		ground = vec3(0.38, 0.41, 0.42);
	}
	vec3 clear = mix(horizon, zenith, pow(above, 0.47));
	clear = mix(clear, ground, smoothstep(0.0, 0.42, -elevation));
	vec2 sheet = EYEDIR.xz / (above + 0.21) * vec2(1.8, 2.7) + vec2(5.2, 1.4);
	float clouds = cloud_noise(sheet) * 0.55;
	clouds += cloud_noise(sheet * 2.07 + vec2(1.2, 3.7)) * 0.29;
	clouds += cloud_noise(sheet * 4.1 + vec2(-2.1, 2.6)) * 0.16;
	float sky_mask = smoothstep(0.005, rain ? 0.092 : 0.18, elevation);
	float coverage = smoothstep(rain ? 0.31 : 0.48, rain ? 0.68 : 0.70, clouds) * sky_mask;
	vec3 cloud_dark = night ? vec3(0.064, 0.089, 0.138) : vec3(0.70, 0.77, 0.82);
	vec3 cloud_light = night ? vec3(0.105, 0.135, 0.190) : vec3(0.95, 0.96, 0.96);
	if (rain && !night) {
		cloud_dark = vec3(0.42, 0.46, 0.51);
		cloud_light = vec3(0.69, 0.72, 0.75);
	}
	vec3 layer = mix(cloud_dark, cloud_light, smoothstep(0.43, 0.83, clouds));
	COLOR = mix(clear, layer, coverage);
}
