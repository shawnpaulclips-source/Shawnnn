shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_back;
// Soft glowing air around something hot. Put it on a sphere or a stretched capsule.
#include "gore_common.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.50, 0.85, 0.16);
uniform float strength : hint_range(0.0, 1.0) = 0.35;
uniform float drift = 0.03;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float core = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float n = texture(gore_noise, vec2(wp.x + wp.z, wp.y) * 0.35 + vec2(TIME * drift, -TIME * drift * 1.6)).r;
	// Thin out near the face so walking in does not hit a flat sheet.
	float near = smoothstep(0.15, 1.0, length(VERTEX));
	ALBEDO = tint * (0.5 + 0.6 * n);
	ALPHA = core * core * (0.35 + n) * strength * near;
}
