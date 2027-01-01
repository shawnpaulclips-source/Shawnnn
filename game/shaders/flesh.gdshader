shader_type spatial;
render_mode cull_disabled;
// Shared by skin and the meat layer under it. CUSTOM0 holds the rest-pose
// position, so wounds stay glued to the body however it moves.

const int MAX_WOUNDS = 24;

uniform vec4 wound_a[MAX_WOUNDS]; // xyz start, w radius
uniform vec4 wound_b[MAX_WOUNDS]; // xyz end, w depth 0..1, negative when the wound is old
uniform int wound_count = 0;
uniform bool is_meat = false;
uniform float shrink = 0.0;
uniform bool has_albedo = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 skin_a : source_color = vec3(0.30, 0.33, 0.24);
uniform vec3 skin_b : source_color = vec3(0.17, 0.12, 0.11);
uniform vec3 rot_glow : source_color = vec3(0.35, 0.75, 0.08);
uniform float corrosion = 0.5;

varying vec3 rest;

void vertex() {
	rest = CUSTOM0.xyz;
	VERTEX -= NORMAL * shrink;
}

void fragment() {
	float n1 = texture(noise_tex, rest.xy * 2.1 + rest.z * 1.3).r;
	float n2 = texture(noise_tex, rest.zy * 7.0 + rest.x * 5.0).r;
	float ragged = (n2 - 0.5) * 0.012;
	float rim = 1.0;
	float blood = 0.0;
	float old = 0.0;
	for (int i = 0; i < wound_count; i++) {
		vec3 a = wound_a[i].xyz;
		vec3 ba = wound_b[i].xyz - a;
		vec3 pa = rest - a;
		float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
		float d = length(pa - ba * h) + ragged;
		float r = wound_a[i].w;
		if (is_meat) {
			r *= abs(wound_b[i].w);
		}
		if (d < r) {
			discard;
		}
		float edge = (d - r) / 0.014;
		if (edge < rim) {
			rim = edge;
			old = step(wound_b[i].w, 0.0);
		}
		vec3 low = rest - mix(a, wound_b[i].xyz, h);
		float run = 1.0 - smoothstep(0.0, 0.05 + r * 5.0, -low.y);
		blood = max(blood, step(low.y, 0.0) * run * (1.0 - smoothstep(r * 0.5, r + 0.012, length(low.xz) + ragged * 2.0)));
	}
	vec3 flesh = mix(vec3(0.42, 0.03, 0.03), vec3(0.20, 0.008, 0.012), n2);
	if (is_meat) {
		float strand = texture(noise_tex, vec2(rest.x * 16.0 + rest.z * 16.0, rest.y * 2.0)).r;
		ALBEDO = mix(flesh, vec3(0.55, 0.20, 0.16), smoothstep(0.55, 0.8, strand) * 0.6);
		ROUGHNESS = 0.22;
	} else {
		vec3 col;
		if (has_albedo) {
			col = texture(albedo_tex, UV).rgb;
		} else {
			col = mix(skin_a, skin_b, smoothstep(0.35, 0.65, n1));
			col = mix(col, vec3(0.30, 0.05, 0.045), smoothstep(0.62, 0.72, n2 * 0.5 + n1 * 0.5 + corrosion * 0.08));
			col *= 0.65 + 0.6 * n2;
		}
		float crack = 1.0 - smoothstep(0.0, 0.018, abs(n1 - 0.5));
		EMISSION = has_albedo ? vec3(0.0) : rot_glow * crack * corrosion * 0.35;
		float cut = 1.0 - smoothstep(0.0, 1.0, rim);
		vec3 fat = mix(vec3(0.62, 0.44, 0.13), vec3(0.16, 0.13, 0.06), old);
		vec3 wet = mix(vec3(0.15, 0.003, 0.006), vec3(0.018, 0.016, 0.012), old);
		col = mix(col, wet, blood * 0.9);
		col = mix(col, mix(flesh, wet, old), smoothstep(0.0, 0.5, cut));
		col = mix(col, fat, smoothstep(0.55, 0.75, cut));
		ALBEDO = col;
		ROUGHNESS = mix(0.75, 0.2, max(cut, blood));
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
		ALBEDO = flesh * 0.6;
		EMISSION = vec3(0.0);
		ROUGHNESS = 0.25;
	}
}
