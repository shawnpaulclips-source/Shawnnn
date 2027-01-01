shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;

varying flat vec2 seed;

void vertex() {
	seed = INSTANCE_CUSTOM.xy;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = atan(p.y, p.x);
	float s = seed.x * 40.0;
	float edge = 0.6 + 0.13 * sin(a * 5.0 + s) + 0.09 * sin(a * 11.0 + s * 2.3) + 0.06 * sin(a * 19.0 + s * 4.1);
	float d = length(p) / edge;
	if (d > 1.0) {
		discard;
	}
	ALBEDO = mix(vec3(0.16, 0.004, 0.006), vec3(0.07, 0.002, 0.003), smoothstep(0.5, 1.0, d) * seed.y);
	ROUGHNESS = 0.18;
	ALPHA = smoothstep(1.0, 0.88, d) * 0.94;
}
