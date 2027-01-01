shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// A bruised sky. day 1 is burnt orange, 0 is sick green night.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float day = 1.0;
uniform float storm = 0.0;
uniform float flash = 0.0;
varying vec3 dir;

void vertex() {
	dir = VERTEX;
}

void fragment() {
	vec3 d = normalize(dir);
	float up = clamp(d.y, 0.0, 1.0);
	vec3 low = mix(vec3(0.05, 0.085, 0.035), vec3(0.50, 0.205, 0.075), day);
	vec3 high = mix(vec3(0.008, 0.014, 0.012), vec3(0.085, 0.045, 0.065), day);
	vec3 c = mix(low, high, pow(up, 0.55));
	vec2 uv = d.xz / (up + 0.18);
	float n = texture(noise_tex, uv * 0.11 + TIME * 0.0015).r * 0.65 + texture(noise_tex, uv * 0.33 - TIME * 0.002).r * 0.35;
	float cloud = smoothstep(0.42, 0.72, n + storm * 0.25);
	c = mix(c, mix(high * 0.7, low * 0.55, n), cloud * 0.85);
	// The pillar of smoke where the warhead fell, due north.
	float x = atan(d.x, -d.z);
	float column = smoothstep(0.17 + 0.5 * smoothstep(0.28, 0.5, up), 0.0, abs(x + (n - 0.5) * 0.2)) * smoothstep(0.75, 0.3, up);
	c = mix(c, high * 0.45 + low * 0.14 * n, column * 0.8);
	c *= 1.0 - storm * 0.55;
	ALBEDO = c + vec3(0.75, 0.8, 0.95) * flash * (0.35 + n);
}
