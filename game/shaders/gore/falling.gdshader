shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// Ash or black rain: one mesh of quads wrapped around the head, moved only here.
// Each quad keeps its random home in CUSTOM0.xyz and its size in CUSTOM0.w.

uniform vec3 tint : source_color = vec3(0.62, 0.60, 0.57);
uniform float opacity : hint_range(0.0, 1.0) = 0.8;
uniform vec3 velocity = vec3(0.25, -0.45, 0.1); // a positive y makes ash fall upward past a sinking helicopter
uniform float sway = 0.35;
uniform float size = 0.012;
uniform float stretch = 0.0; // metres of streak along the velocity, for rain
uniform float box = 9.0;

varying float shade;

void vertex() {
	vec3 cam = CAMERA_POSITION_WORLD;
	float s = CUSTOM0.w;
	vec3 at = CUSTOM0.xyz * box + velocity * TIME * (0.7 + 0.6 * s);
	at += sway * vec3(sin(TIME * 0.7 + s * 40.0), 0.0, cos(TIME * 0.5 + s * 70.0));
	vec3 rel = mod(at - cam, box) - box * 0.5;
	vec3 to_cam = normalize(-rel);
	vec3 up_axis = stretch > 0.0 ? normalize(velocity) : normalize(vec3(sin(TIME + s * 50.0), 1.0, 0.3));
	vec3 side = normalize(cross(up_axis, to_cam));
	vec3 top = stretch > 0.0 ? up_axis * stretch : cross(to_cam, side) * size * (0.4 + s);
	rel += side * VERTEX.x * size * (0.4 + s) + top * VERTEX.y;
	float dist = length(rel);
	// Fade in the far edge of the box and anything close enough to hit the eye.
	shade = smoothstep(0.25, 0.9, dist) * (1.0 - smoothstep(box * 0.36, box * 0.5, dist));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(cam + rel, 1.0)).xyz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	ALBEDO = tint;
	ALPHA = (1.0 - smoothstep(0.5, 1.0, length(p))) * shade * opacity;
}
