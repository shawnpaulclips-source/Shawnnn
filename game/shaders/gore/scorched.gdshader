shader_type spatial;
// Walls, floors, cars and props after the flash. Same uniforms as shaders/grime.gdshader, plus the group below.
#include "gore_common.gdshaderinc"

uniform vec3 base : source_color = vec3(0.3);
uniform vec3 dirt : source_color = vec3(0.1, 0.08, 0.06);
uniform vec3 stripe : source_color = vec3(0.3);
uniform float stripe_top = -1.0;
uniform float tile = 0.0;
uniform float rough = 0.85;
uniform float metal = 0.0;
uniform float scale = 0.35;
uniform bool has_albedo = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;

group_uniforms fallout;
uniform float burn : hint_range(0.0, 1.0) = 0.3;
uniform float ember : hint_range(0.0, 1.0) = 0.0;
uniform float ash : hint_range(0.0, 1.0) = 0.5;
uniform float wet : hint_range(0.0, 1.0) = 0.0; // black rain
uniform float rust : hint_range(0.0, 1.0) = 0.0;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 w = abs(wn);
	bool is_wall = w.y < 0.6;
	vec2 uv = !is_wall ? wp.xz : (w.x > 0.6 ? wp.zy : wp.xy);
	vec4 big = texture(gore_noise, uv * scale);
	vec4 fine = texture(gore_noise, uv * scale * 5.0);
	vec3 col = has_albedo ? texture(albedo_tex, UV).rgb : base;
	if (is_wall) {
		col = mix(col, stripe, step(wp.y, stripe_top));
	}
	float worn = smoothstep(0.42, 0.66, big.r * 0.7 + fine.r * 0.3);
	col = mix(col, dirt, worn * 0.8);
	col *= 0.75 + fine.b * 0.5;
	float height = fine.r * 0.5 + fine.b * 0.3;
	if (tile > 0.0) {
		vec2 g = abs(fract(uv / tile) - 0.5);
		float seam = smoothstep(0.485, 0.495, max(g.x, g.y));
		col *= 1.0 - 0.55 * seam;
		height -= seam * 0.6;
	}
	float r = clamp(rough + (big.r - 0.5) * 0.5, 0.15, 1.0);
	float m = metal * (1.0 - worn);

	float rusted = smoothstep(0.95 - rust, 1.15 - rust, big.r * 0.5 + fine.g * 0.5);
	col = mix(col, mix(vec3(0.20, 0.055, 0.02), vec3(0.07, 0.03, 0.02), fine.b), rusted);
	m *= 1.0 - rusted;

	float plate = texture(gore_cracks, uv * scale * 2.2).r;
	float soot = smoothstep(1.05 - burn * 1.1, 1.35 - burn * 1.1, big.r * 0.8 + fine.r * 0.35);
	float seam = 1.0 - smoothstep(0.0, 0.12, plate);
	col = mix(col, vec3(0.014, 0.012, 0.011) * (0.6 + fine.b), soot * 0.94);
	height -= seam * soot * 1.2;
	EMISSION = vec3(1.0, 0.20, 0.02) * seam * soot * ember * (0.7 + 0.5 * sin(TIME * 1.9 + big.r * 25.0));

	if (wet > 0.0) {
		// Black rain: streaks down walls, puddles on floors.
		float streak = is_wall ? texture(gore_noise, vec2(uv.x * 2.2, uv.y * 0.12 + TIME * 0.006)).r : big.r;
		float soak = smoothstep(0.95 - wet * 0.6, 1.1 - wet * 0.6, streak + 0.22);
		col = mix(col, vec3(0.010, 0.011, 0.010), soak * 0.88);
		r = mix(r, 0.07, soak);
		height *= 1.0 - soak * (is_wall ? 0.3 : 0.95);
	}
	if (ash > 0.0) {
		float settle = smoothstep(1.15 - ash, 1.35 - ash, wn.y * 0.75 + fine.r * 0.3 + big.r * 0.25) * (1.0 - wet);
		col = mix(col, vec3(0.34, 0.33, 0.31) * (0.8 + 0.3 * fine.b), settle * 0.92);
		r = mix(r, 0.97, settle);
		m *= 1.0 - settle;
		height = mix(height, big.r * 1.5 + fine.b * 0.1, settle);
		EMISSION *= 1.0 - settle * 0.8;
	}
	ALBEDO = col;
	ROUGHNESS = r;
	METALLIC = m;
	NORMAL = bump(NORMAL, VERTEX, height, 0.012);
}
