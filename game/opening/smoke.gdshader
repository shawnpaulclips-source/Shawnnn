shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// A tall column of smoke on one card, so it costs one draw call.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = normalize((CAMERA_POSITION_WORLD - at) * vec3(1.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(cross(vec3(0.0, 1.0, 0.0), to), 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(to, 0.0), vec4(at, 1.0));
}

void fragment() {
	float up = 1.0 - UV.y;
	float n = texture(noise_tex, vec2(UV.x * 0.55, UV.y * 1.2 + TIME * 0.045)).r * 0.6
		+ texture(noise_tex, vec2(UV.x * 1.5 + 0.4, UV.y * 2.8 + TIME * 0.09)).r * 0.4;
	float lean = 0.5 + up * up * 0.16;
	float width = mix(0.07, 0.34, pow(up, 0.7));
	float body = 1.0 - smoothstep(width * 0.35, width, abs(UV.x - lean) + (n - 0.5) * 0.24);
	ALBEDO = mix(vec3(0.022, 0.019, 0.017), vec3(0.16, 0.13, 0.10), smoothstep(0.35, 0.7, n) * (0.35 + up * 0.65));
	ALPHA = clamp(body * smoothstep(0.0, 0.03, up) * (1.0 - smoothstep(0.55, 1.0, up)) * 0.93, 0.0, 1.0);
}
