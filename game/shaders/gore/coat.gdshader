shader_type spatial;
render_mode depth_draw_never, shadows_disabled;
// Blood film laid over hands and weapons as a material_overlay. Driven by blood_coat.gd.
#include "gore_common.gdshaderinc"

uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float dry : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(0.52, 0.02, 0.03);
uniform float scale = 5.0;
uniform vec3 run_axis = vec3(0.0, 0.0, 1.0); // the way runs travel, in mesh space
uniform float run_speed = 0.05; // metres a second

varying vec3 at;

void vertex() {
	at = VERTEX;
	VERTEX += NORMAL * 0.0006;
}

void fragment() {
	vec2 uv = vec2(at.x + at.z * 0.73, at.y + at.z * 0.31) * scale;
	vec4 n = texture(gore_noise, uv);
	float along = dot(at, run_axis);
	vec3 over = at - run_axis * along;
	float run = texture(gore_noise, vec2((over.x + over.y + over.z) * scale * 3.0, (along - TIME * run_speed * (1.0 - dry)) * scale * 0.6)).r;
	float cover = smoothstep(1.02 - amount, 1.10 - amount, n.r * 0.6 + run * 0.4 + n.b * 0.08);
	float flake = smoothstep(0.04, 0.16, texture(gore_cracks, uv * 2.5).r);
	cover *= mix(1.0, flake, dry * 0.8);
	ALBEDO = mix(tint * (0.55 + run * 0.6), BLOOD_DRY * 1.3, dry);
	ROUGHNESS = mix(0.1, 0.8, dry);
	SPECULAR = 0.7;
	NORMAL = bump(NORMAL, VERTEX, cover * (0.6 + run * 0.6), 0.0016 * (1.0 - dry * 0.6));
	ALPHA = cover * 0.94;
}
