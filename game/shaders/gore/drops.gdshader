shader_type spatial;
render_mode shadows_disabled;
// Flying blood. COLOR comes from the particle system.

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.08;
	SPECULAR = 0.8;
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	EMISSION = COLOR.rgb * edge * 0.5 + COLOR.rgb * max(COLOR.g - COLOR.r, 0.0) * 2.0;
}
