shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, blend_mix, fog_disabled;
// Thirst closes in from the edges, blood loss turns everything gray, and
// radiation swims across the eyes.
uniform float dry = 0.0;
uniform float pale = 0.0;
uniform float sick = 0.0;
uniform float flash = 0.0;

void vertex() {
	POSITION = vec4(UV * 2.0 - 1.0, 1.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float swim = sin(p.x * 7.0 + TIME * 1.3) * sin(p.y * 6.0 - TIME * 1.1) * 0.5 + 0.5;
	float edge = smoothstep(1.25 - 0.7 * dry, 1.5, r + swim * 0.12);
	float a = max(edge * dry, pale * (0.35 + 0.5 * smoothstep(0.3, 1.3, r)));
	vec3 c = mix(vec3(0.23, 0.17, 0.12), vec3(0.42, 0.42, 0.44), pale);
	float s = sick * smoothstep(0.55, 1.4, r) * swim * 0.55;
	c = mix(c, vec3(0.34, 0.42, 0.06), s / max(s + a, 0.001));
	a = clamp(a + s, 0.0, 0.92);
	ALBEDO = mix(c, vec3(1.0, 0.96, 0.88), flash);
	ALPHA = max(a, flash);
}
