shader_type spatial;
// World-space concrete, tile and painted steel without any texture files.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 base : source_color = vec3(0.3);
uniform vec3 dirt : source_color = vec3(0.1, 0.08, 0.06);
uniform vec3 stripe : source_color = vec3(0.3);
uniform float stripe_top = -1.0;
uniform float tile = 0.0;
uniform float rough = 0.85;
uniform float metal = 0.0;
uniform float scale = 0.35;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 w = abs(wn);
	vec2 uv = w.y > 0.6 ? wp.xz : (w.x > 0.6 ? wp.zy : wp.xy);
	float big = texture(noise_tex, uv * scale).r;
	float fine = texture(noise_tex, uv * scale * 6.0).r;
	vec3 col = base;
	if (w.y < 0.6) {
		col = mix(col, stripe, step(wp.y, stripe_top));
	}
	float worn = smoothstep(0.42, 0.66, big * 0.7 + fine * 0.3);
	col = mix(col, dirt, worn * 0.85);
	col *= 0.75 + fine * 0.5;
	if (w.y < 0.6) {
		col *= mix(0.45, 1.0, smoothstep(0.0, 0.5, wp.y + (fine - 0.5) * 0.4));
	}
	if (tile > 0.0) {
		vec2 g = abs(fract(uv / tile) - 0.5);
		col *= 1.0 - 0.55 * smoothstep(0.485, 0.495, max(g.x, g.y));
	}
	ALBEDO = col;
	ROUGHNESS = clamp(rough + (big - 0.5) * 0.5, 0.15, 1.0);
	METALLIC = metal * (1.0 - worn);
}
