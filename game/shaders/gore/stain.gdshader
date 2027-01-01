shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
// Every mark left on the world, drawn as one MultiMesh.
// INSTANCE_CUSTOM: x seed, y birth second, z kind, w wetness kept (1 blood, 0 chalk, soot or ash)
// COLOR: rgb fresh colour, a strength. Kinds are listed in gore_fx.gd.
#include "gore_common.gdshaderinc"

uniform float now = 0.0;

varying flat vec4 info;
varying flat vec4 tint;

void vertex() {
	info = INSTANCE_CUSTOM;
	tint = COLOR;
}

float seg(vec2 p, vec2 a, vec2 b, float r) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - r;
}

void fragment() {
	float seed = info.x;
	float age = max(now - info.y, 0.0);
	int kind = int(info.z + 0.5);
	vec2 off = vec2(seed * 7.31, seed * 3.77);
	vec2 p = UV * 2.0 - 1.0;
	vec4 n = texture(gore_noise, UV * 0.55 + off);
	float d; // below 0 is inside

	if (kind == 0 || kind == 1) {
		// Splat or slow pool: a ragged body with flung droplets around it.
		float grow = kind == 1 ? mix(0.25, 1.0, 1.0 - exp(-age * 0.22)) : mix(0.55, 1.0, smoothstep(0.0, 0.12, age));
		float a = atan(p.y, p.x);
		// Sampled on a circle, so there is no seam and the lobes stay round.
		vec2 ring = vec2(cos(a), sin(a));
		float lobes = texture(gore_noise, ring * 0.10 + off).r;
		float spikes = texture(gore_noise, ring * 0.42 + off.yx).r;
		float len = length(p);
		float body = kind == 1 ? 0.84 + (n.r - 0.5) * 0.35 : 0.28 + lobes * 0.26 + smoothstep(0.55, 0.95, spikes) * 0.36;
		d = len - body * grow;
		if (kind == 0) {
			float drops = texture(gore_noise, UV * 0.8 + off).g * 0.5 + len * 0.22 - 0.235;
			d = min(d, max(drops, len - 0.97 * grow));
		}
	} else if (kind == 2) {
		// Wall splat. The quad is twice as tall as wide; runs grow down from the splat.
		vec2 q = vec2(p.x, UV.y * 4.0 - 1.0);
		float a = atan(q.y, q.x);
		vec2 ring = vec2(cos(a), sin(a));
		float lobes = texture(gore_noise, ring * 0.10 + off).r;
		float spikes = texture(gore_noise, ring * 0.42 + off.yx).r;
		float from_mid = length(q);
		d = from_mid - (0.28 + lobes * 0.24 + smoothstep(0.55, 0.95, spikes) * 0.34);
		float drops = texture(gore_noise, vec2(UV.x, UV.y * 2.0) * 0.8 + off).g * 0.5 + from_mid * 0.22 - 0.235;
		d = min(d, max(drops, from_mid - 0.97));
		float cell = floor(UV.x * 9.0);
		float r1 = hash1(cell + seed * 91.0);
		float r2 = hash1(cell * 3.7 + seed * 53.0);
		float mid = (cell + 0.5 + (r2 - 0.5) * 0.5) / 9.0;
		float inside = 1.0 - abs(mid * 2.0 - 1.0) * 1.5;
		float len = max(inside, 0.0) * r1 * 2.7 * (1.0 - exp(-age * (0.25 + r2 * 0.5)));
		float x = (UV.x - mid) * 2.0 + (n.r - 0.5) * 0.03;
		float w = 0.030 + 0.018 * r2;
		float run = abs(x) - w * (1.0 - 0.45 * clamp(q.y / max(len, 0.01), 0.0, 1.0));
		run = max(run, max(q.y - len, -q.y));
		run = min(run, length(vec2(x, (q.y - len) * 0.6)) - w * 1.15 * step(0.1, len));
		d = min(d, run);
	} else if (kind == 3) {
		// Hand print, fingers toward the top of the quad.
		d = length((p - vec2(0.0, 0.34)) * vec2(1.0, 0.95)) - 0.33;
		d = min(d, seg(p, vec2(-0.25, 0.08), vec2(-0.36, -0.52), 0.078));
		d = min(d, seg(p, vec2(-0.08, 0.02), vec2(-0.12, -0.74), 0.084));
		d = min(d, seg(p, vec2(0.09, 0.02), vec2(0.12, -0.68), 0.082));
		d = min(d, seg(p, vec2(0.24, 0.10), vec2(0.35, -0.42), 0.070));
		d = min(d, seg(p, vec2(0.27, 0.42), vec2(0.66, 0.06), 0.088));
		d = max(d + 0.03, (n.b * 0.6 + n.r * 0.4 - 0.66) * 0.5);
	} else if (kind == 4) {
		// Boot print, toe toward the top of the quad.
		d = min(seg(p, vec2(0.0, -0.45), vec2(0.03, 0.02), 0.34), seg(p, vec2(0.0, 0.62), vec2(0.0, 0.66), 0.27));
		d = max(d, 0.055 - abs(fract(p.y * 4.5 + abs(p.x) * 0.9) - 0.5) * 0.35);
		d = max(d, (n.r - 0.72) * 0.6);
	} else {
		// One dab of a finger or chalk stroke.
		d = length(p) - 0.86 + (n.b - 0.5) * 0.2;
		d = max(d, (n.b - 0.58 - info.w * 0.4) * 0.8);
	}

	float soft = max(fwidth(d), 0.004);
	float cover = 1.0 - smoothstep(-soft, soft, d);
	if (cover < 0.01) {
		discard;
	}
	float wet = info.w;
	float dry = smoothstep(15.0, 110.0, age + n.r * 30.0) * wet;
	vec3 brown = vec3(tint.r * 0.24 + tint.g * 0.1, tint.r * 0.06 + tint.g * 0.3, tint.r * 0.03 + tint.b * 0.2);
	float thick = smoothstep(0.0, 0.18, -d);
	vec3 col = mix(tint.rgb, brown, dry);
	col *= mix(1.25, 0.6, thick * wet);
	col = mix(col, brown * 0.5, wet * dry * (1.0 - smoothstep(0.0, 0.05, -d))); // dried rim
	ALBEDO = col;
	ROUGHNESS = mix(0.95, mix(0.10, 0.62, dry), wet);
	SPECULAR = mix(0.2, 0.7, wet);
	NORMAL = bump(NORMAL, VERTEX, thick * 0.8 + n.r * 0.35 * thick, 0.004 * wet);
	// Green fluid keeps a faint light of its own.
	EMISSION = tint.rgb * max(tint.g - tint.r, 0.0) * 1.6 * (1.0 - dry);
	ALPHA = cover * tint.a * mix(0.80, 0.97, thick);
}
