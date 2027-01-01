shader_type sky;
// Overcast sky with a lit horizon and, in the distance, the ash column.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 top : source_color = vec3(0.06, 0.07, 0.09);
uniform vec3 horizon : source_color = vec3(0.45, 0.25, 0.14);
uniform vec3 glow : source_color = vec3(0.9, 0.42, 0.15);
uniform vec3 glow_dir = vec3(0.0, 0.0, -1.0);
uniform float cloud = 0.6;
uniform float plume = 0.0;
uniform float drift = 0.002;

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec3 col = mix(horizon, top, smoothstep(0.0, 0.45, up));
	float facing = max(dot(normalize(vec3(d.x, 0.0, d.z)), normalize(glow_dir)), 0.0);
	col += glow * pow(facing, 7.0) * exp(-up * 9.0) * 0.8;
	vec2 uv = d.xz / (up + 0.16);
	float c = texture(noise_tex, uv * 0.09 + TIME * drift).r * 0.65 + texture(noise_tex, uv * 0.31 - TIME * drift * 1.6).r * 0.35;
	col = mix(col, mix(top * 0.55, horizon * 0.8, exp(-up * 5.0)), smoothstep(0.42, 0.62, c) * cloud * smoothstep(0.0, 0.08, up));
	if (plume > 0.0) {
		// A stalk that leans with the wind and spreads under the cloud deck.
		vec3 g = normalize(glow_dir);
		float ahead = dot(d, g);
		float x = dot(d, normalize(cross(g, vec3(0.0, 1.0, 0.0)))) / max(ahead, 0.01);
		float y = d.y / max(ahead, 0.01);
		float wob = (texture(noise_tex, vec2(x * 1.4, y * 1.1 - TIME * 0.0015)).r - 0.5) * 0.16;
		float width = 0.045 + 0.05 * y + 0.34 * smoothstep(0.30, 0.52, y) * (1.0 - smoothstep(0.55, 0.78, y));
		float body = (1.0 - smoothstep(width * 0.75, width, abs(x - y * 0.10 + wob))) * step(0.0, ahead) * (1.0 - smoothstep(0.55, 0.72, y + wob));
		float lit = texture(noise_tex, vec2(x * 2.6 + 0.3, y * 2.2)).r;
		vec3 ashen = mix(vec3(0.075, 0.062, 0.058), horizon * 0.9, lit * lit * 0.9) + glow * 0.30 * exp(-y * 7.0);
		col = mix(col, ashen, body * plume);
	}
	COLOR = col;
}
