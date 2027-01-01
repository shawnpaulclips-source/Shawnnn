// Skin, and the raw meat under it. Same wound uniforms as shaders/flesh.gdshaderinc.
#include "gore_common.gdshaderinc"

#ifndef MAX_WOUNDS
#define MAX_WOUNDS 24
#endif

uniform vec4 wound_a[MAX_WOUNDS]; // xyz start, w radius
uniform vec4 wound_b[MAX_WOUNDS]; // xyz end, w depth 0..1, negative when the wound is old
uniform int wound_count = 0;
uniform bool is_meat = false;
uniform float shrink = 0.0;
uniform bool has_albedo = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;

group_uniforms look;
uniform bool has_rest = true; // false for rigid meshes that have no CUSTOM0
uniform float grain_scale = 1.0; // raise for small animals, lower for giants
uniform vec3 skin_a : source_color = vec3(0.47, 0.47, 0.37);
uniform vec3 skin_b : source_color = vec3(0.33, 0.22, 0.20);
uniform float corrosion : hint_range(0.0, 1.0) = 0.5;
uniform vec3 rot_glow : source_color = vec3(0.45, 0.85, 0.12);
uniform float burn : hint_range(0.0, 1.0) = 0.0;
uniform float ember : hint_range(0.0, 1.0) = 0.0;
uniform float melt : hint_range(0.0, 1.0) = 0.0;
uniform vec4 melt_at = vec4(0.0); // rest position and radius; radius 0 melts everything
uniform float blood : hint_range(0.0, 1.0) = 0.0;
uniform float blood_dry : hint_range(0.0, 1.0) = 0.0;
uniform float ash : hint_range(0.0, 1.0) = 0.0;
uniform float beat = 0.0; // metres a heart or lung swells by
uniform float beat_rate = 1.1;

group_uniforms wound_edges;
uniform float curl = 1.0; // how far edges lift once open
uniform int fresh_from = 24; // wounds from this index on are still opening
uniform float fresh : hint_range(0.0, 1.0) = 1.0; // 0 just cut, 1 fully open

varying vec3 rest;
varying float melted;

// Blends a front and a side projection, so nothing smears round the edge of a limb.
vec4 wrap(vec3 p, vec2 s, float side) {
	return mix(texture(gore_noise, vec2(p.x + p.y * 0.05, p.y + p.z * 0.45) * s),
			texture(gore_noise, vec2(p.z + 0.37, p.y + p.x * 0.45) * s), side);
}

void vertex() {
	rest = has_rest ? CUSTOM0.xyz : VERTEX;
	VERTEX -= NORMAL * shrink;
#ifndef INTACT
	if (curl > 0.0 && !is_meat) {
		for (int i = 0; i < wound_count; i++) {
			vec3 a = wound_a[i].xyz;
			vec3 ba = wound_b[i].xyz - a;
			vec3 pa = rest - a;
			float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
			float gap = length(pa - ba * h) - wound_a[i].w;
			float open = i >= fresh_from ? fresh : 1.0;
			VERTEX += NORMAL * 0.006 * curl * open * (1.0 - smoothstep(0.0, 0.03, abs(gap)));
		}
	}
#endif
	melted = melt;
	if (melt > 0.0) {
		if (melt_at.w > 0.0) {
			melted *= 1.0 - smoothstep(melt_at.w * 0.5, melt_at.w, distance(rest, melt_at.xyz));
		}
		float run = textureLod(gore_noise, vec2(rest.x * 3.0 + rest.z * 2.0, rest.y * 0.35), 0.0).r;
		VERTEX.y -= melted * (0.008 + 0.055 * run * run);
		VERTEX -= NORMAL * melted * 0.012 * (1.0 - run);
	}
	if (beat > 0.0) {
		float t = fract(TIME * beat_rate);
		float lub = exp(-60.0 * (t - 0.12) * (t - 0.12)) + 0.6 * exp(-90.0 * (t - 0.42) * (t - 0.42));
		VERTEX += NORMAL * beat * lub;
	}
}

void fragment() {
	vec3 facing = abs(cross(dFdx(rest), dFdy(rest)));
	float side = smoothstep(0.3, 0.7, facing.x / max(facing.x + facing.z, 1e-12));
	vec3 q = rest * grain_scale;
	vec2 uv = vec2(q.x + q.z * 0.73, q.y + q.z * 0.31);
	vec4 big = wrap(q, vec2(1.7), side);
	vec4 fine = wrap(q + big.r * 0.01, vec2(6.3), side);
	vec4 runs = wrap(q, vec2(13.0, 0.9), side);
	float ragged = (fine.r - 0.5) * 0.014 + (fine.b - 0.5) * 0.004;

	float rim = 1.0;
	float raw = 0.0;
	float old = 0.0;
	float bled = 0.0;
	for (int i = 0; i < wound_count; i++) {
		vec3 a = wound_a[i].xyz;
		vec3 ba = wound_b[i].xyz - a;
		vec3 pa = rest - a;
		float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
		float d = length(pa - ba * h) + ragged;
		float r = wound_a[i].w * (i >= fresh_from ? mix(0.45, 1.0, fresh) : 1.0);
		if (is_meat) {
			r *= abs(wound_b[i].w);
		}
#ifndef INTACT
		if (d < r) {
			discard;
		}
#endif
		float was = step(wound_b[i].w, 0.0);
		float edge = (d - r) / 0.017;
		if (edge < rim) {
			rim = edge;
			old = was;
		}
		raw = max(raw, 1.0 - smoothstep(0.0, 0.045, d - r));
		// Blood runs down from the wound in narrow uneven trails.
		vec3 low = rest - mix(a, wound_b[i].xyz, h);
		float gone = clamp(-low.y / (0.05 + r * 6.0), 0.0, 1.0);
		float width = (r * 0.8 + 0.007) * (1.0 - gone);
		float run = smoothstep(0.0, 0.006, width - length(low.xz) * (0.55 + runs.r * 1.1) + (fine.b - 0.5) * 0.004);
		bled = max(bled, step(low.y, 0.0) * step(0.001, 1.0 - gone) * run * (1.0 - was * 0.25));
	}

	float cut = 1.0 - smoothstep(0.0, 1.0, rim);
	vec3 gore_red = mix(vec3(0.44, 0.026, 0.024), vec3(0.17, 0.006, 0.010), fine.r);
	vec3 wet = mix(BLOOD_FRESH, BLOOD_OLD, old);
	vec3 col;
	vec3 glow = vec3(0.0);
	float rough;
	float height;
	float spec = 0.5;

	if (is_meat) {
		// Long fibres, pale sinew between the bundles, dark pooled blood in the dips.
		float strand = mix(runs.r, runs.b, 0.25);
		float bundle = wrap(q + big.r * 0.02, vec2(4.0, 1.1), side).r;
		col = has_albedo ? texture(albedo_tex, UV).rgb * (0.7 + 0.5 * strand) : mix(gore_red, vec3(0.50, 0.11, 0.085), strand * 0.45);
		col = mix(col, vec3(0.60, 0.42, 0.33), smoothstep(0.62, 0.80, bundle * 0.6 + strand * 0.4) * 0.5);
		col = mix(col, vec3(0.16, 0.012, 0.05), smoothstep(0.55, 0.95, big.a) * 0.55);
		col *= 0.45 + 0.75 * smoothstep(0.15, 0.6, strand);
		col = mix(col, wet * 0.5, cut * 0.8);
		height = strand * 0.7 + bundle * 0.5;
		rough = mix(0.16, 0.38, strand);
		spec = 0.7;
	} else {
		float sores = smoothstep(0.62 - corrosion * 0.22, 0.70 - corrosion * 0.20, big.r * 0.62 + fine.r * 0.38);
		if (has_albedo) {
			col = texture(albedo_tex, UV).rgb;
		} else {
			col = mix(skin_a, skin_b, smoothstep(0.3, 0.7, big.r));
			col = mix(col, vec3(0.16, 0.13, 0.19), smoothstep(0.45, 0.95, big.a) * 0.55);
			col *= 0.72 + 0.5 * fine.b;
		}
		vec3 sore = mix(vec3(0.20, 0.022, 0.020), vec3(0.28, 0.20, 0.06), smoothstep(0.35, 0.75, fine.g));
		float sore_amount = sores * smoothstep(0.1, 0.6, corrosion);
		col = mix(col, sore, sore_amount * 0.85);
		float split = (1.0 - smoothstep(0.0, 0.12, texture(gore_cracks, uv * 1.25).r)) * smoothstep(0.35, 1.0, corrosion);
		col = mix(col, vec3(0.05, 0.012, 0.010), split * 0.8);
		glow = rot_glow * split * smoothstep(0.55, 1.0, corrosion) * (0.35 + 0.25 * sin(TIME * 1.7 + big.r * 12.0));
		height = fine.b * 0.35 + fine.r * 0.4 - split * 0.9 - sore_amount * 0.5;
		rough = mix(0.72, 0.28, sore_amount);

		if (melted > 0.0) {
			float wax = wrap(q + big.r * 0.06, vec2(3.6, 0.8), side).r * 0.7 + big.r * 0.3;
			vec3 slick = mix(vec3(0.30, 0.040, 0.035), vec3(0.56, 0.31, 0.23), smoothstep(0.30, 0.60, wax));
			slick = mix(slick, vec3(0.62, 0.50, 0.33), smoothstep(0.66, 0.82, wax) * 0.6);
			float m = smoothstep(0.0, 0.5, melted);
			col = mix(col, slick, m * 0.88);
			rough = mix(rough, 0.2, m);
			height = mix(height, wax * 2.2, m);
			glow *= 1.0 - m;
		}
		if (burn > 0.0) {
			float plate = texture(gore_cracks, uv * 2.1 + fine.r * 0.03).r;
			float b = smoothstep(0.0, 0.25, burn * 1.25 - big.r * 0.5 * (1.0 - burn));
			vec3 coal = mix(vec3(0.012, 0.010, 0.010), vec3(0.075, 0.062, 0.055), fine.b * smoothstep(0.1, 0.5, plate));
			float seam = 1.0 - smoothstep(0.0, 0.16, plate);
			coal = mix(coal, vec3(0.24, 0.022, 0.012), seam * 0.75);
			col = mix(col, coal, b);
			rough = mix(rough, mix(0.9, 0.35, seam), b);
			height = mix(height, smoothstep(0.0, 0.35, plate) * 1.3 + fine.b * 0.3, b);
			float breath = 0.6 + 0.4 * sin(TIME * 2.3 + big.r * 20.0);
			glow = mix(glow, vec3(1.0, 0.20, 0.02) * seam * seam * ember * breath * 1.6, b);
		}

		// From the hole outward: torn muscle, yellow fat, then bruised skin.
		vec3 fat = mix(mix(vec3(0.60, 0.50, 0.27), vec3(0.46, 0.30, 0.13), fine.g), vec3(0.11, 0.09, 0.04), old);
		col = mix(col, mix(vec3(0.20, 0.03, 0.07), vec3(0.05, 0.055, 0.035), old), raw * 0.55);
		col = mix(col, fat, smoothstep(0.20, 0.38, cut));
		col = mix(col, mix(gore_red, wet, old), smoothstep(0.52, 0.66, cut + (fine.b - 0.5) * 0.2));
		rough = mix(rough, 0.22, smoothstep(0.1, 0.5, cut));
		height += cut * 1.2;
		glow *= 1.0 - cut;
	}

	float film = bled;
	if (blood > 0.0) {
		float streak = wrap(q, vec2(4.0, 0.7), side).r;
		film = max(film, smoothstep(1.02 - blood, 1.14 - blood, big.r * 0.45 + streak * 0.55 + fine.b * 0.08));
	}
	vec3 film_col = mix(wet, BLOOD_DRY, blood_dry * (1.0 - old));
	col = mix(col, film_col, film * 0.93);
	rough = mix(rough, mix(0.13, 0.7, blood_dry), film);
	height = mix(height, 0.9 + big.r * 0.3, film * 0.7);
	glow *= 1.0 - film;

	vec3 n = NORMAL;
#ifndef INTACT
	if (!FRONT_FACING) {
		// Inside of the body seen through a hole.
		n = -n;
		col = gore_red * 0.45;
		glow = vec3(0.0);
		rough = 0.25;
	}
#endif
	if (ash > 0.0) {
		float up = (INV_VIEW_MATRIX * vec4(n, 0.0)).y;
		float dust = smoothstep(0.95 - ash, 1.25 - ash, up * 0.6 + fine.r * 0.5);
		col = mix(col, vec3(0.36, 0.35, 0.33) * (0.75 + 0.4 * fine.b), dust * 0.9);
		rough = mix(rough, 0.95, dust);
	}
	ALBEDO = col;
	NORMAL = bump(n, VERTEX, height, 0.0032 / grain_scale);
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = glow;
}
