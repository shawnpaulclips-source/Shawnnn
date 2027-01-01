shader_type spatial;
render_mode cull_disabled;
// A strip of skin that rolls back as the blade drags. UV.y runs from the root (0) to the free end (1).
#include "gore_common.gdshaderinc"

uniform float peeled : hint_range(0.0, 1.0) = 1.0;
uniform float strip_length = 0.12;
uniform float roll_radius = 0.016;
uniform vec3 skin_a : source_color = vec3(0.47, 0.47, 0.37);

void vertex() {
	// The free end lifts first; everything past the peel front winds onto a roll.
	float along = UV.y * strip_length;
	float front = (1.0 - peeled) * strip_length;
	float past = max(along - front, 0.0);
	float turn = past / roll_radius;
	float r = roll_radius * (1.0 + turn * 0.05);
	VERTEX.y = along - past + sin(turn) * r;
	VERTEX.z = (1.0 - cos(turn)) * r;
	NORMAL = vec3(0.0, -sin(turn), cos(turn));
}

void fragment() {
	vec4 n = texture(gore_noise, UV * vec2(0.25, 0.9));
	float edge = abs(UV.x - 0.5) * 2.0 + (n.b - 0.5) * 0.35;
	if (edge > 0.95) {
		discard;
	}
	vec3 under = mix(vec3(0.50, 0.03, 0.03), vec3(0.70, 0.46, 0.15), smoothstep(0.45, 0.9, n.r) * 0.7);
	vec3 over = skin_a * (0.6 + 0.6 * n.r);
	over = mix(over, BLOOD_FRESH, smoothstep(0.5, 0.95, edge));
	ALBEDO = FRONT_FACING ? under : over;
	ROUGHNESS = FRONT_FACING ? 0.18 : 0.6;
	NORMAL = bump(FRONT_FACING ? NORMAL : -NORMAL, VERTEX, n.r, 0.003);
}
