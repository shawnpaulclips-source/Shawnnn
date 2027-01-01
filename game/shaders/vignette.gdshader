shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float hurt = 0.0;
uniform float black = 0.0;
uniform float slow = 0.0;

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float edge = smoothstep(1.0 - hurt * 0.75, 1.15, d) * clamp(hurt * 1.5, 0.0, 1.0);
	float cold = smoothstep(0.45, 1.3, d) * slow * 0.6;
	ALBEDO = mix(mix(vec3(0.04, 0.10, 0.16), vec3(0.35, 0.0, 0.01), step(cold, edge)), vec3(0.0), black);
	ALPHA = max(max(edge, cold), black);
}
