shader_type spatial;
render_mode cull_back;
// Paper map of the valley: contour lines, a road, a river, one town painted out.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

void fragment() {
	vec2 p = UV * vec2(1.8, 1.0);
	float h = texture(noise_tex, p * 0.55).r;
	float l = abs(fract(h * 16.0) - 0.5) / max(fwidth(h * 16.0), 1e-4);
	vec3 col = mix(vec3(0.62, 0.58, 0.42), vec3(0.42, 0.50, 0.32), smoothstep(0.42, 0.58, h));
	col = mix(vec3(0.40, 0.28, 0.16), col, clamp(l * 0.7, 0.45, 1.0));
	float river = abs(p.y - 0.55 - 0.12 * sin(p.x * 4.0) - (texture(noise_tex, vec2(p.x, 0.3)).r - 0.5) * 0.3);
	col = mix(vec3(0.16, 0.30, 0.42), col, smoothstep(0.008, 0.012, river));
	float road = abs(p.y - 0.9 + p.x * 0.38 + 0.03 * sin(p.x * 9.0));
	col = mix(vec3(0.5, 0.08, 0.05), col, smoothstep(0.004, 0.007, road));
	vec2 grid = abs(fract(p * 6.0) - 0.5);
	col *= 1.0 - 0.3 * smoothstep(0.490, 0.497, max(grid.x, grid.y));
	float blot = length((p - vec2(0.75, 0.38)) * vec2(1.0, 1.5)) + (texture(noise_tex, p * 1.7).r - 0.5) * 0.12;
	col = mix(vec3(0.03, 0.03, 0.035), col, smoothstep(0.10, 0.108, blot));
	float ringed = abs(length(p - vec2(1.3, 0.25)) - 0.1);
	col = mix(vec3(0.6, 0.03, 0.02), col, smoothstep(0.005, 0.008, ringed));
	ALBEDO = col * (0.85 + 0.3 * texture(noise_tex, p * 3.0).r);
	ROUGHNESS = 0.8;
}
