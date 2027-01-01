shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Fire on a card that turns to face you around its own upright axis.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = normalize((CAMERA_POSITION_WORLD - at) * vec3(1.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(cross(vec3(0.0, 1.0, 0.0), to), 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(to, 0.0), vec4(at, 1.0));
}

void fragment() {
	vec2 p = UV;
	float up = 1.0 - p.y;
	float seed = MODEL_MATRIX[3].x * 3.7;
	float n = texture(noise_tex, vec2(p.x * 0.5 + seed, p.y * 0.42 + TIME * 0.55)).r * 0.6
		+ texture(noise_tex, vec2(p.x * 1.1 - seed, p.y * 0.8 + TIME * 0.95)).r * 0.4;
	float x = abs(p.x - 0.5 + (n - 0.5) * 0.35 * up) * 2.0;
	float heat = (1.0 - x * (1.0 + up * 1.7)) * 1.25 - up * 0.9 + (n - 0.5) * 1.5;
	heat *= smoothstep(0.0, 0.06, up);
	heat = clamp(heat, 0.0, 1.0);
	ALBEDO = mix(vec3(0.75, 0.10, 0.01), vec3(1.0, 0.72, 0.26), heat * heat) * smoothstep(0.02, 0.35, heat) * 1.5;
}
