shader_type spatial;
render_mode depth_draw_never, shadows_disabled;
// A person burned onto a wall: bleached paint around a dark outline.
#include "gore_common.gdshaderinc"

uniform sampler2D people : filter_linear_mipmap, repeat_disable;
uniform int pose : hint_range(0, 2) = 0;
uniform float strength : hint_range(0.0, 1.0) = 0.9;

void fragment() {
	vec4 n = texture(gore_noise, UV * 0.8 + float(pose) * 0.37);
	vec2 uv = UV + (n.rb - 0.5) * 0.012;
	float body = texture(people, vec2((clamp(uv.x, 0.01, 0.99) + float(pose)) / 3.0, uv.y)).r;
	vec2 p = UV * 2.0 - 1.0;
	float halo = (1.0 - smoothstep(0.35, 0.98, length(p))) * 0.35;
	ALBEDO = mix(vec3(0.55, 0.51, 0.44), vec3(0.012, 0.010, 0.010), body);
	ROUGHNESS = 0.95;
	ALPHA = mix(halo, 0.95, body) * strength * (0.72 + 0.4 * n.r);
}
