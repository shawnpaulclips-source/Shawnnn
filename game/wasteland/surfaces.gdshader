shader_type spatial;
// Every static surface in the wasteland. UV2.x picks the texture, UV2.y is glow,
// COLOR.rgb tints, COLOR.a is roughness, CUSTOM0.x is how
// much sky it sees, and CUSTOM0.y is daylight leaking in through windows.
// Sunlight is worked out here, so indoor faces stay dark without shadow maps.
uniform sampler2DArray surfaces : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 sun_dir = vec3(0.4, 0.55, 0.5);
uniform vec3 sun_color : source_color = vec3(1.0, 0.62, 0.36);
uniform float sun = 1.0;
uniform vec3 sky_color : source_color = vec3(0.5, 0.36, 0.28);
uniform float glow = 1.0;
uniform float wet = 0.0;

varying float sky;
varying float leak;
varying vec3 wn;
varying vec3 wp;

void vertex() {
	sky = CUSTOM0.x;
	leak = CUSTOM0.y;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = texture(surfaces, vec3(UV, UV2.x)).rgb * COLOR.rgb;
	// Dirt gathers where walls meet the floor.
	if (abs(wn.y) < 0.6) {
		col *= mix(0.5, 1.0, smoothstep(-0.05, 0.55, wp.y));
	}
	float soaked = wet * sky * clamp(wn.y + 0.35, 0.0, 1.0);
	col *= 1.0 - 0.45 * soaked;
	ALBEDO = col;
	ROUGHNESS = mix(COLOR.a, 0.15, soaked);
	SPECULAR = 0.35;
	AO = mix(0.75, 1.0, sky);
	float lit = max(dot(normalize(wn), normalize(sun_dir)), 0.0) * sun;
	EMISSION = col * (sun_color * lit + sky_color * (0.22 + 0.2 * wn.y) * sun) * sky
			+ col * (mix(sun_color, sky_color, 0.35) * leak * sun + UV2.y * glow);
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		float d = max(dot(NORMAL, LIGHT), 0.0);
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * d / PI;
		float h = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
		float shine = mix(90.0, 6.0, ROUGHNESS);
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * d * pow(h, shine) * (1.0 - ROUGHNESS) * 0.35;
	}
}
