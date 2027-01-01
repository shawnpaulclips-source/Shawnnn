shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;
// Gas mask lens: breath fogs it, a thumb clears it, blood can hit it. Driven by visor.gd.
#include "gore_common.gdshaderinc"

const int WIPES = 8;
uniform vec4 wipe[WIPES]; // xy start, zw end, in lens UV
uniform float wiped[WIPES]; // 1 just wiped, 0 fogged over again
uniform float breath : hint_range(0.0, 1.0) = 0.0;
uniform float spatter : hint_range(0.0, 1.0) = 0.0;
uniform vec3 fog : source_color = vec3(0.62, 0.66, 0.60);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec4 n = texture(gore_noise, UV * 1.3);
	float mist = breath * smoothstep(1.5, 0.1, length(p - vec2(0.0, 0.75))) * (0.75 + 0.35 * n.r);
	for (int i = 0; i < WIPES; i++) {
		if (wiped[i] > 0.0) {
			vec2 a = wipe[i].xy;
			vec2 ba = wipe[i].zw - a;
			vec2 pa = UV - a;
			float d = length(pa - ba * clamp(dot(pa, ba) / max(dot(ba, ba), 1e-5), 0.0, 1.0)) + (n.b - 0.5) * 0.02;
			mist *= 1.0 - wiped[i] * (1.0 - smoothstep(0.07, 0.11, d));
		}
	}
	// Small drops, with thin runs below the biggest of them.
	float bead = (1.0 - texture(gore_noise, UV * vec2(1.5, 1.1) + 0.3).g) * 0.75 + n.r * 0.3;
	float trail = texture(gore_noise, vec2(UV.x * 5.0, UV.y * 0.25)).r * 0.9 + n.r * 0.2;
	float drop = smoothstep(1.06 - spatter * 0.22, 1.09 - spatter * 0.22, max(bead, trail));
	float rim = smoothstep(0.86, 1.0, max(abs(p.x), abs(p.y)));
	vec3 col = mix(fog, vec3(0.20, 0.004, 0.006), drop);
	ALBEDO = mix(col, vec3(0.01), rim);
	ALPHA = max(max(mist * 0.72, drop * 0.9), rim);
}
